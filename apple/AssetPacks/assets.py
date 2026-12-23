#!/usr/bin/env python3
"""Package content asset packs and verify shipping bundles; no network or credentials."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import sqlite3
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
MANIFESTS = Path(__file__).parent / 'manifests'
# Play Asset Delivery equivalents of the iOS download policies: module name and delivery type.
ANDROID_PACKS = {
    'hadith': ('hadith', 'on-demand'),
    'supplications': ('supplications', 'fast-follow'),
    'quran-translations': ('quran_translations', 'on-demand'),
    'lexicon': ('lexicon', 'on-demand'),
    'rulings-v2': ('rulings', 'on-demand'),
    # The closest match to "essential": Play installs it with the app, so figures never wait on a download.
    'figures': ('figures', 'install-time'),
}
# Android ships a different file than the iOS manifest names: the iOS rulings pack leaves out
# rohani (rohani.ir is under US sanctions, App Review guideline 5), Android keeps it.
ANDROID_SOURCES = {
    'build/rulings/dist/rulings-apple.db': 'build/rulings/dist/rulings.db',
}
# Authorities App Review rejects; checked in the iOS rulings pack.
APPLE_EXCLUDED_AUTHORITIES = ('rohani',)
APPLE_EXCLUDED_HOSTS = ('rohani.ir',)


def db_hash(path):
    with path.open("rb") as file:
        digest = hashlib.sha256()
        header = file.read(100)
        # SQLite changes these header fields when writing equivalent databases.
        digest.update(header[:24] + header[28:92] + header[100:])
        while chunk := file.read(1024 * 1024):
            digest.update(chunk)
        return digest.hexdigest()


def archive_matches(archive, manifest, root, scratch):
    """True when an .aar already holds this manifest and equivalent databases; ba-package output is not byte-reproducible."""
    if not archive.is_file():
        return False
    with tempfile.TemporaryDirectory(dir=scratch) as extracted:
        try:
            subprocess.run(["xcrun", "aa", "extract", "-i", str(archive), "-d", extracted], check=True, capture_output=True)
            packed = Path(extracted)
            record = json.loads((packed / "Manifest.json").read_text())
            record.pop("toolsVersion", None)
            # ba-package stores platforms as a set, so their order varies between runs.
            ordered = lambda pack: {**pack, "platforms": sorted(pack.get("platforms", []))}
            return ordered(record) == ordered(manifest) and all(
                db_hash(packed / "Contents" / entry["fileDestination"])
                == db_hash(root / entry["fileSource"]) for entry in manifest["fileSelectors"]
            )
        except (OSError, ValueError, subprocess.CalledProcessError):
            return False


def validate_quran(root=ROOT, manifests=MANIFESTS):
    sources = root / 'apple/Muntathir/Resources/Quran'
    expected = {p.stem for p in sources.glob('*.db') if p.stem not in {'quran', 'en.qarai'}}
    path = manifests / 'quran-translations.json'
    pack = json.loads(path.read_text())
    assert pack['assetPackID'] == 'quran-translations'
    assert pack['downloadPolicy'] == {'onDemand': {}} and 'language' not in pack
    assert pack['platforms'] == ['iOS', 'macOS']
    found = set()
    for selector in pack['fileSelectors']:
        source = (path.parent / pack['sourceRoot'] / selector['fileSource']).resolve()
        translation = source.stem
        assert translation in expected and translation not in found, f'Unexpected/duplicate translation: {translation}'
        assert source == sources / f'{translation}.db'
        assert selector['fileDestination'] == f'Quran/{translation}.db'
        with sqlite3.connect(source.as_uri() + '?mode=ro', uri=True) as db:
            assert db.execute('PRAGMA quick_check').fetchone() == ('ok',), source
            assert db.execute('SELECT count(*), min("index"), max("index") FROM quran WHERE trim(text) != ""').fetchone() == (6236, 1, 6236), source
        found.add(translation)
    assert found == expected and len(found) == 12, 'Expected exactly 12 downloadable translations'
    return [path]


def validate_hadith(pack_id="hadith", root=ROOT, manifests=MANIFESTS):
    folder = "Hadith" if pack_id == "hadith" else "Supplications"
    path = manifests / f'{pack_id}.json'
    pack = json.loads(path.read_text())
    selector, = pack['fileSelectors']
    source = (path.parent / pack['sourceRoot'] / selector['fileSource']).resolve()
    assert pack['assetPackID'] == pack_id
    if pack_id == 'supplications':
        assert pack['downloadPolicy'] == {
            'essential': {'installationEventTypes': ['firstInstallation', 'subsequentUpdate']}
        }, 'Supplications must install as an essential pack'
    else:
        assert pack['downloadPolicy'] == {'onDemand': {}}
    assert 'language' not in pack
    assert pack['platforms'] == ['iOS', 'macOS']
    assert source == root / f'build/hadith/dist/{pack_id}.db'
    assert selector['fileDestination'] == f'{folder}/{pack_id}.db'
    with sqlite3.connect(source.as_uri() + '?mode=ro', uri=True) as db:
        assert db.execute('PRAGMA quick_check').fetchone() == ('ok',)
        assert db.execute('PRAGMA application_id').fetchone() == (1230262606,)
        assert db.execute('PRAGMA user_version').fetchone()[0] == (9 if pack_id == 'hadith' else 8)
        if pack_id == 'hadith':
            assert db.execute('SELECT count(*), count(DISTINCT hadith_id) FROM nahj_legacy').fetchone() == (2260, 800)
        assert db.execute('SELECT count(*) FROM hadith').fetchone()[0] > 0
        assert not db.execute('PRAGMA foreign_key_check').fetchall()
        prayer_count = db.execute("SELECT count(*) FROM hadith h JOIN book b ON b.id=h.book_id WHERE b.collection_id='openiti-Sahifa-Sajjadiyya'").fetchone()[0]
        assert prayer_count == (54 if pack_id == 'supplications' else 0)
        curated_count = db.execute("SELECT count(*) FROM hadith h JOIN book b ON b.id=h.book_id WHERE b.collection_id='mafatih-supplications'").fetchone()[0]
        assert curated_count == (3 if pack_id == 'supplications' else 0)
        if pack_id == 'supplications':
            assert db.execute('SELECT count(*) FROM supplication_translation').fetchone()[0] >= 3
        # Never publish experimental mappings accidentally.
        assert not db.execute("SELECT name FROM sqlite_master WHERE name IN ('word_form','root','narrator','hadith_relation')").fetchall()
        assert [r[1] for r in db.execute('PRAGMA table_info(hadith_words)')] == ['text']
        for table in ('hadith_words', 'hadith_en'):
            db.execute(f'SELECT rowid FROM {table} WHERE {table} MATCH ? LIMIT 1', ('test',)).fetchall()
    return [path]


def validate_figures(root=ROOT, manifests=MANIFESTS):
    path = manifests / 'figures.json'
    pack = json.loads(path.read_text())
    selector, = pack['fileSelectors']
    source = (path.parent / pack['sourceRoot'] / selector['fileSource']).resolve()
    assert pack['assetPackID'] == 'figures'
    assert pack['downloadPolicy'] == {
        'essential': {'installationEventTypes': ['firstInstallation', 'subsequentUpdate']}
    }, 'Figures must install as an essential pack'
    assert 'language' not in pack and pack['platforms'] == ['iOS', 'macOS']
    assert source == root / 'shared/figures/figures.json'
    assert selector['fileDestination'] == 'Figures/figures.json'
    dataset = json.loads(source.read_text())
    assert dataset.get('people'), 'figures.json has no people'
    return [path]


def validate_prayer_guide(root=ROOT, manifests=MANIFESTS):
    path = manifests / 'prayer-guide.json'
    pack = json.loads(path.read_text())
    assert pack['assetPackID'] == 'prayer-guide'
    assert pack['downloadPolicy'] == {
        'essential': {'installationEventTypes': ['firstInstallation', 'subsequentUpdate']}
    }, 'The prayer guide must install as an essential pack'
    assert 'language' not in pack
    assert pack['platforms'] == ['iOS', 'macOS']
    folder = root / 'apple/AssetPacks/PrayerGuide'
    sources = {(path.parent / pack['sourceRoot'] / s['fileSource']).resolve(): s['fileDestination'] for s in pack['fileSelectors']}
    expected = {p.resolve() for p in folder.iterdir() if not p.name.startswith('.')}
    assert set(sources) == expected, 'prayer-guide.json must list every file in AssetPacks/PrayerGuide'
    assert all(destination == f'PrayerGuide/{source.name}' for source, destination in sources.items())
    lessons = json.loads((folder / 'PrayerLessons.json').read_text())
    assert lessons and all(lessons.values()), 'Every prayer needs lesson steps'
    clips = json.loads((folder / 'PrayerAudio.json').read_text())
    missing = {clip for clip in clips.values() if not (folder / f'prayer-{clip}.m4a').is_file()}
    assert not missing, f'Missing prayer audio: {sorted(missing)}'
    assert (folder / 'PrayerFigure.usdz').stat().st_size > 0
    return [path]


def validate_rulings(root=ROOT, manifests=MANIFESTS):
    path = manifests / 'rulings-v2.json'
    pack = json.loads(path.read_text())
    selector, = pack['fileSelectors']
    source = (path.parent / pack['sourceRoot'] / selector['fileSource']).resolve()
    assert pack['assetPackID'] == 'rulings-v2'
    assert pack['downloadPolicy'] == {'onDemand': {}} and 'language' not in pack
    assert pack['platforms'] == ['iOS', 'macOS']
    assert source == root / 'build/rulings/dist/rulings-apple.db'
    assert selector['fileDestination'] == 'Rulings/rulings.db'
    with sqlite3.connect(source.as_uri() + '?mode=ro', uri=True) as db:
        assert db.execute('PRAGMA quick_check').fetchall() == [('ok',)]
        assert db.execute('PRAGMA application_id').fetchone() == (1179809601,)
        assert db.execute('PRAGMA user_version').fetchone() == (2,)
        assert not db.execute('PRAGMA foreign_key_check').fetchall()
        assert db.execute('SELECT count(*) FROM question').fetchone()[0] > 0
        assert not db.execute("SELECT 1 FROM question WHERE trim(question || answer) = '' LIMIT 1").fetchall()
        assert not db.execute("SELECT 1 FROM placement p JOIN topic t ON t.id=p.topic_id JOIN question q ON q.id=p.question_id WHERE t.authority_code != q.authority_code OR t.language_code != q.language_code LIMIT 1").fetchall()
        assert db.execute("SELECT count(*) FROM question_fts WHERE question_fts MATCH 'الصلاة'").fetchone()[0] > 0
        for code in APPLE_EXCLUDED_AUTHORITIES:
            for table, column in (('authority', 'code'), ('topic', 'authority_code'), ('entry', 'authority_code')):
                assert not db.execute(f'SELECT 1 FROM {table} WHERE {column} = ? LIMIT 1', (code,)).fetchall(), \
                    f'{code} must not ship in the iOS rulings pack; build it with --exclude {code}'
        for host in APPLE_EXCLUDED_HOSTS:
            for table in ('topic', 'entry'):
                assert not db.execute(f"SELECT 1 FROM {table} WHERE url LIKE ? OR url LIKE ? LIMIT 1",
                                      (f'%//{host}%', f'%.{host}%')).fetchall(), f'{host} link in iOS rulings {table}'
    return [path]


def android_pack(manifest, root=ROOT):
    """Copy a validated pack's files into its Gradle asset-pack module, keeping the iOS folder layout."""
    pack = json.loads(Path(manifest).read_text())
    if pack['assetPackID'] not in ANDROID_PACKS:
        return []  # Apple-only content, such as the prayer guide.
    name, delivery = ANDROID_PACKS[pack['assetPackID']]
    module = root / 'android/packs' / name
    build = module / 'build.gradle.kts'
    assert build.exists(), f'Missing asset-pack module {module.relative_to(root)}'
    script = build.read_text()
    assert f'packName = "{name}"' in script and f'deliveryType = "{delivery}"' in script, \
        f'{build.relative_to(root)} must declare pack {name} as {delivery}'
    copied = []
    for selector in pack['fileSelectors']:
        file_source = ANDROID_SOURCES.get(selector['fileSource'], selector['fileSource'])
        source = (Path(manifest).parent / pack['sourceRoot'] / file_source).resolve()
        target = module / 'src/main/assets' / selector['fileDestination']
        if not target.exists() or target.stat().st_size != source.stat().st_size \
                or target.stat().st_mtime < source.stat().st_mtime:
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)
        copied.append(target)
    return copied


def check_bundle(path):
    path = Path(path)
    if path.suffix == '.ipa':
        with zipfile.ZipFile(path) as archive:
            files = archive.namelist()
    else:
        assert path.is_dir() and path.suffix == '.app', 'Expected an .app directory or .ipa'
        files = [str(f.relative_to(path)) for f in path.rglob('*') if f.is_file()]
    # Mac bundles keep Info.plist and extensions in Contents/ and resources in Contents/Resources/.
    mac = path.suffix == '.app' and (path / 'Contents/Info.plist').is_file()
    contents = path / 'Contents' if mac else path
    resources = contents / 'Resources' if mac else path
    expected = {'quran.db', 'en.qarai.db'}
    app_databases = {Path(f).name for f in files if f.endswith('.db') and '.appex/' not in f and '.xctest/' not in f and '/Watch/' not in f}
    widget_databases = {Path(f).name for f in files if f.endswith('.db') and 'MuntathirWidgets.appex/' in f}
    # The Sermons section reads its small database straight from the app bundle.
    assert app_databases == expected | {'sermons.db'}, f'Unexpected app databases: {app_databases}'
    assert widget_databases == expected, f'Unexpected widget databases: {widget_databases}'
    assert any('Extensions/MuntathirAssetDownloader.appex/' in f for f in files), 'Missing Hadith downloader extension'
    def metadata(relative):
        if path.suffix == '.ipa':
            with zipfile.ZipFile(path) as archive:
                name, = [f for f in files if f.endswith('.app/' + relative) and '/Watch/' not in f and '.appex/' not in f.split('/' + relative)[0]]
                return plistlib.loads(archive.read(name))
        return plistlib.loads((contents / relative).read_bytes())
    if path.suffix == '.ipa':
        with zipfile.ZipFile(path) as archive:
            size_file, = [f for f in files if f.endswith('.app/AssetDownloadSizes.json') and '/Watch/' not in f]
            sizes = json.loads(archive.read(size_file))
    else:
        sizes = json.loads((resources / 'AssetDownloadSizes.json').read_text())
    assert all(isinstance(sizes.get(pack), int) and sizes[pack] > 0 for pack in ('hadith', 'supplications', 'quran-translations', 'rulings-v2', 'figures', 'prayer-guide')), 'Missing download size estimates'
    info = metadata('Info.plist')
    downloader = metadata('Extensions/MuntathirAssetDownloader.appex/' + ('Contents/Info.plist' if mac else 'Info.plist'))
    assert downloader.get('CFBundleDisplayName'), 'Missing downloader display name required by App Store validation'
    assert info.get('BAHasManagedAssetPacks') is True
    assert info.get('BAUsesAppleHosting') is True
    assert info.get('BAAppGroupID') == 'group.com.aljaroudi.Muntathir'

    assert not any(Path(f).name in {'hadith.db', 'supplications.db', 'rijal.db', 'rulings.db'} for f in files if '.xctest/' not in f), 'Content DB bundled unexpectedly'
    packed = {'figures.json', 'PrayerLessons.json', 'PrayerAudio.json', 'PrayerFigure.usdz'}
    assert not any(Path(f).name in packed or (Path(f).name.startswith('prayer-') and f.endswith('.m4a'))
                   for f in files if '.xctest/' not in f), 'Asset-pack content bundled unexpectedly'
    print('Verified only Arabic and English are bundled in app and widget')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=['validate', 'package', 'android', 'check-bundle'])
    parser.add_argument('path', nargs='?')
    parser.add_argument('--content', choices=['hadith', 'supplications', 'quran', 'rulings', 'lexicon', 'figures', 'prayer-guide', 'all'], default='hadith')
    args = parser.parse_args()
    manifests = []
    if args.command != 'check-bundle':
        if args.content in ('hadith', 'all'): manifests += validate_hadith()
        if args.content in ('supplications', 'all'): manifests += validate_hadith('supplications')
        if args.content in ('quran', 'all'): manifests += validate_quran()
        if args.content in ('lexicon', 'all'):
            import runpy
            builder = runpy.run_path(str(ROOT / 'shared/lexicon/build.py'))
            builder['validate'](builder['PACK'])
            manifests.append(MANIFESTS / 'lexicon.json')
        if args.content in ('rulings', 'all'): manifests += validate_rulings()
        if args.content in ('figures', 'all'): manifests += validate_figures()
        if args.content in ('prayer-guide', 'all'): manifests += validate_prayer_guide()
    if args.command == 'package':
        output = Path(args.path).resolve() if args.path else ROOT / 'apple/build/AssetPacks/archives'
        output.mkdir(parents=True, exist_ok=True)
        if args.content in ('quran', 'all'):
            # Old per-language archives would collide with the new pack in Xcode local testing.
            for obsolete in output.glob('quran-*.aar'):
                if obsolete.name != 'quran-translations.aar': obsolete.unlink()
        repackaged = 0
        for manifest in manifests:
            archive = output / (manifest.stem + '.aar')
            # Repackaging identical content still changes the archive by a few bytes, so keep matching archives.
            if archive_matches(archive, json.loads(manifest.read_text()), ROOT, output):
                print(f'{manifest.stem}: unchanged, {archive.stat().st_size:,} B')
                continue
            # Package beside the archive first so a failed run never leaves the pack missing.
            with tempfile.TemporaryDirectory(dir=output) as stage:
                staged = Path(stage) / archive.name
                subprocess.run(['xcrun', 'ba-package', 'package', str(manifest), '--output-path', str(staged)], check=True)
                os.replace(staged, archive)
            repackaged += 1
            print(f'{manifest.stem}: repackaged, {archive.stat().st_size:,} B')
        # The UI uses archive byte counts, never rounded MB constants treated as bytes.
        metadata_path = ROOT / 'apple/Muntathir/Resources/AssetDownloadSizes.json'
        old_metadata = metadata_path.read_text() if metadata_path.exists() else '{}'
        sizes = json.loads(old_metadata)
        for manifest in manifests:
            sizes[manifest.stem] = (output / (manifest.stem + '.aar')).stat().st_size
        metadata = json.dumps(sizes, indent=2) + '\n'
        if metadata != old_metadata:
            metadata_path.write_text(metadata)
        print(f'Repackaged {repackaged} of {len(manifests)} asset packs in {output}')
    elif args.command == 'android':
        copied = [path for manifest in manifests for path in android_pack(manifest)]
        print(f'Copied {len(copied)} files into {len(manifests)} Android asset-pack modules')
    elif args.command == 'check-bundle':
        assert args.path, 'Provide an .app or .ipa path'
        check_bundle(args.path)
    else:
        print(f'Validated {len(manifests)} asset-pack manifests and database contents')


if __name__ == '__main__':
    main()

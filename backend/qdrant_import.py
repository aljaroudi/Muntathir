#!/usr/bin/env python3
"""Resumable Qdrant import from existing batch artifacts; never calls Gemini."""
import argparse
import json
import math
import os
from pathlib import Path
import urllib.request
import uuid
from ingest import PROFILE, digest, atomic_json, validate_vector, search_keys

SERVING_PROFILE = 'gemini-embedding-2:1536:search-v1'
POINT_BATCH_BYTES = 32 * 1024 * 1024

class Client:
    def __init__(self, url=None, api_key=None):
        self.api_key = api_key if api_key is not None else os.environ.get('QDRANT_API_KEY')
        self.url = (url or os.environ.get('QDRANT_URL', 'http://127.0.0.1:56333')).rstrip('/')
    def call(self, method, path, body=None):
        headers = {'Content-Type':'application/json'}
        if self.api_key: headers['api-key'] = self.api_key
        request = urllib.request.Request(self.url + path, data=None if body is None else json.dumps(body).encode(), headers=headers, method=method)
        with urllib.request.urlopen(request, timeout=120) as response:
            return json.load(response)['result']

def project(vector):
    validate_vector(vector)
    prefix=vector[:1536];norm=math.sqrt(sum(x*x for x in prefix))
    if not norm: raise ValueError('Zero embedding prefix')
    return [x/norm for x in prefix]

def compact(item):
    nav=item['navigation'];kind=item['kind']
    if kind=='quran': return {'kind':kind,'chapter':nav['chapter'],'verse':nav['verse']}
    if kind=='hadith': return {'kind':kind,'book':nav['book'],'chapter':nav['chapterFile'],'number':nav['number']}
    if kind=='figure': return {'kind':kind,'id':nav['id']}
    if kind=='dua': return {'kind':kind,'id':nav['dua_id'], **({'locator':nav['locator']} if 'locator' in nav else {})}
    if kind=='rulings': return {'kind':kind, 'authority':nav['authority'], 'language':nav['language'], 'id':nav['id']}
    raise ValueError('Unknown content kind')

def load_manifest(work):
    manifest=json.loads((work/'manifest.json').read_text())
    if manifest['profile']!=PROFILE: raise ValueError('Profile mismatch')
    uuid.UUID(manifest['revision'])
    return manifest

def search_eligibility(manifest):
    arabic = {t['item_id']: t['full_text'] for t in manifest['texts'] if t['language'] == 'ar'}
    result = {}
    quran = [item['id'] for item in manifest['items'] if item['kind'] == 'quran']
    if any(key not in arabic for key in quran):
        raise ValueError('Missing canonical Arabic Quran text')
    keys = search_keys([arabic[key] for key in quran])
    for key, text in zip(quran, keys, strict=True):
        result[key] = sum(c.isalpha() and '\u0600' <= c <= '\u06ff' for c in text) >= 7
    for item in manifest['items']:
        if item['kind'] != 'quran':
            result[item['id']] = True
    return result


def backfill_eligibility(work, client, collection=None):
    manifest = load_manifest(work)
    eligibility = search_eligibility(manifest)
    if collection is None:
        aliases = client.call('GET', '/aliases')['aliases']
        collection = next(a['collection_name'] for a in aliases if a['alias_name'] == 'search')
    # Validate revision before mutating a serving collection.
    page = client.call('POST', f'/collections/{collection}/points/scroll', {'limit': 1, 'with_payload': ['revision'], 'with_vector': False})
    if not page['points'] or page['points'][0]['payload']['revision'] != manifest['revision']:
        raise ValueError('Collection revision differs from manifest')
    client.call('PUT', f'/collections/{collection}/index?wait=true', {'field_name': 'search_eligible', 'field_schema': 'bool'})
    texts = {t['id']: t for t in manifest['texts']}
    quran_ids = {i['id'] for i in manifest['items'] if i['kind'] == 'quran'}
    for eligible in (True, False):
        ids = [p['id'] for p in manifest['passages'] if texts[p['text_id']]['item_id'] in quran_ids and eligibility[texts[p['text_id']]['item_id']] == eligible]
        for start in range(0, len(ids), 256):
            client.call('POST', f'/collections/{collection}/points/payload?wait=true', {'points': ids[start:start + 256], 'payload': {'search_eligible': eligible}})
    return collection

def point_batches(points):
    batch = []
    size = len(json.dumps({'points': []}))
    for point in points:
        # Client.call uses the same ASCII JSON encoding.
        point_size = len(json.dumps(point)) + 2
        if batch and size + point_size > POINT_BATCH_BYTES:
            yield batch
            batch = []
            size = len(json.dumps({'points': []}))
        if size + point_size > POINT_BATCH_BYTES:
            raise ValueError(f"Point {point['id']} exceeds the Qdrant request limit")
        batch.append(point)
        size += point_size
    if batch:
        yield batch

def import_corpus(work, client):
    manifest=load_manifest(work)
    eligibility=search_eligibility(manifest)
    fingerprint=digest(json.dumps({k:manifest[k] for k in ('revision','profile','items','sources','texts','passages')},sort_keys=True,ensure_ascii=False))
    collection='search_'+manifest['revision'].replace('-','')+'_'+fingerprint[:12]
    items={r['id']:r for r in manifest['items']};texts={r['id']:r for r in manifest['texts']};sources={r['id']:r for r in manifest['sources']}
    path=work/'qdrant-progress.json';progress=json.loads(path.read_text()) if path.exists() else {}
    if progress and (progress['hash']!=fingerprint or progress['url']!=client.url): raise ValueError('Manifest or destination changed; use a new work directory')
    collections=client.call('GET','/collections')['collections']
    exists=any(c['name']==collection for c in collections)
    if not exists:
        client.call('PUT','/collections/'+collection,{'vectors':{'size':1536,'distance':'Cosine','on_disk':False},'hnsw_config':{'m':0},'optimizers_config':{'indexing_threshold':0},'on_disk_payload':True})
        progress={}
    offset=progress.get('offset',0)
    for start in range(offset,len(manifest['passages']),128):
        points=[]
        for p in manifest['passages'][start:start+128]:
            text=texts[p['text_id']];item=items[text['item_id']]
            if text['revision_id']!=manifest['revision'] or text['full_text'][p['start_offset']:p['end_offset']]!=p['text']:raise ValueError('Invalid passage offsets/revision')
            if digest(PROFILE+':'+p['input'])!=p['input_hash']:raise ValueError('Changed embedding input')
            vector=project(json.loads((work/'vectors'/(p['input_hash']+'.json')).read_text()))
            payload={**p,'search_eligible':eligibility[item['id']],'item_id':item['id'],'kind':item['kind'],'source_id':item['source_id'],'language':text['language'],
                'ref':compact(item),'revision':manifest['revision'],'profile':SERVING_PROFILE,'manifest_hash':fingerprint,
                'text_revision':text,'source':sources[item['source_id']],'title':item['title'],'reference':item['reference']}
            points.append({'id':p['id'],'vector':vector,'payload':payload})
        for batch in point_batches(points):
            client.call('PUT',f'/collections/{collection}/points?wait=true',{'points':batch})
        progress={'hash':fingerprint,'url':client.url,'collection':collection,'offset':start+len(points),'validated':False}
        atomic_json(path,progress)
        if start%4096==0:print(f"Imported {progress['offset']}/{len(manifest['passages'])}",flush=True)
    for field,schema in [('search_eligible','bool'),('kind','keyword'),('source_id','keyword'),('language','keyword'),('item_id','keyword'),('ref.book','keyword'),('ref.chapter','integer'),('ref.verse','integer'),('ref.number','integer'),('search_text',{'type':'text','tokenizer':'word','lowercase':True,'scoring':True})]:
        # ref.chapter is numeric for Quran, string for Hadith; only Quran reference lookup uses this index.
        client.call('PUT',f'/collections/{collection}/index?wait=true',{'field_name':field,'field_schema':schema})
    expected={p['id']:p['input_hash'] for p in manifest['passages']};seen=set();cursor=None
    while True:
        page=client.call('POST',f'/collections/{collection}/points/scroll',{'limit':1000,'offset':cursor,'with_payload':['input_hash','manifest_hash','profile'],'with_vector':False})
        for p in page['points']:
            if expected.get(p['id'])!=p['payload']['input_hash'] or p['payload']['manifest_hash']!=fingerprint or p['payload']['profile']!=SERVING_PROFILE:raise ValueError('Collection verification failed')
            seen.add(p['id'])
        cursor=page['next_page_offset']
        if cursor is None:break
    if seen!=set(expected):raise ValueError('Collection incomplete')
    backfill_eligibility(work, client, collection)
    progress['validated']=True;atomic_json(path,progress)
    print(json.dumps({'collection':collection,'points':len(seen),'validated':True}),flush=True)
    return collection

def activate(work,client):
    state=json.loads((work/'qdrant-progress.json').read_text())
    if not state['validated'] or state['url']!=client.url:raise ValueError('Import must validate before activation')
    manifest=load_manifest(work)
    fingerprint=digest(json.dumps({k:manifest[k] for k in ('revision','profile','items','sources','texts','passages')},sort_keys=True,ensure_ascii=False))
    if fingerprint!=state['hash']:raise ValueError('Manifest changed since validation')
    count=client.call('POST',f"/collections/{state['collection']}/points/count",{'exact':True})['count']
    if count!=len(manifest['passages']):raise ValueError('Collection count changed')
    aliases=client.call('GET','/aliases')['aliases']
    actions=[{'delete_alias':{'alias_name':'search'}}] if any(a['alias_name']=='search' for a in aliases) else []
    actions.append({'create_alias':{'alias_name':'search','collection_name':state['collection']}})
    client.call('POST','/collections/aliases',{'actions':actions})
    print('Activated '+state['collection'])

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command',choices=['import','activate','backfill-eligibility']);parser.add_argument('--workdir',required=True);parser.add_argument('--url')
    args=parser.parse_args();client=Client(args.url)
    {'import': import_corpus, 'activate': activate, 'backfill-eligibility': backfill_eligibility}[args.command](Path(args.workdir),client)

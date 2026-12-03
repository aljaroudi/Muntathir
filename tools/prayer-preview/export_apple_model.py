"""Export the active native-rig lesson scene from build_prototype.py -- --lesson."""
from pathlib import Path
from tempfile import TemporaryDirectory

import bpy
from pxr import Sdf, Usd, UsdSkel, UsdUtils

destination = Path(__file__).resolve().parents[2] / "apple/AssetPacks/PrayerGuide/PrayerFigure.usdz"
assert bpy.data.objects.get("MakeHuman default"), "Build the native lesson scene before exporting."
with TemporaryDirectory() as directory:
    layer = Path(directory) / "PrayerFigure.usdc"
    bpy.ops.wm.usd_export(filepath=str(layer), export_animation=True, convert_orientation=True,
                          export_global_forward_selection="NEGATIVE_Z", export_global_up_selection="Y",
                          export_textures_mode="NEW")
    stage = Usd.Stage.Open(str(layer))
    animation = next(p for p in stage.Traverse() if p.IsA(UsdSkel.Animation))
    # RealityKit starts its clock at the first animated sample. Preserve the opening standing hold.
    for attribute in animation.GetAttributes():
        if attribute.GetNumTimeSamples():
            attribute.Set(attribute.Get(0), 0)
    stage.GetRootLayer().Save()
    assert UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(str(layer)), str(destination))

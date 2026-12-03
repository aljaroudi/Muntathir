plugins {
    alias(libs.plugins.android.asset.pack)
}

// Installed with the app (the iOS "essential" pack) and read through the regular AssetManager.
assetPack {
    packName = "figures"
    dynamicDelivery {
        deliveryType = "install-time"
    }
}

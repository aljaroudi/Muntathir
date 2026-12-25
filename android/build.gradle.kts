plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.android.asset.pack) apply false
    alias(libs.plugins.android.test) apply false
    alias(libs.plugins.androidx.baselineprofile) apply false
    alias(libs.plugins.kotlin.jvm) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.kotlin.serialization) apply false
    alias(libs.plugins.ksp) apply false
    alias(libs.plugins.hilt) apply false
    alias(libs.plugins.androidx.room) apply false
    alias(libs.plugins.spotless)
}

spotless {
    val ktlint = libs.versions.ktlint.get()
    kotlin {
        target("**/src/**/*.kt")
        ktlint(ktlint)
    }
    kotlinGradle {
        target("*.kts", "*/*.kts", "*/*/*.kts")
        ktlint(ktlint)
    }
}

// bundletool from Google Maven, so no local install is needed: ./gradlew bundletool --args="version"
val bundletool: Configuration by configurations.creating

dependencies {
    bundletool(libs.bundletool)
    // install-apks uses ddmlib, which needs the Kotlin stdlib that bundletool's POM omits.
    bundletool(kotlin("stdlib", libs.versions.kotlin.get()))
}

tasks.register<JavaExec>("bundletool") {
    description = "Runs bundletool, e.g. --args=\"build-apks --local-testing ...\"."
    classpath = bundletool
    mainClass = "com.android.tools.build.bundletool.BundleToolMain"
    workingDir = rootDir
}

// Generate one matching set of wrappers and native libraries for phone, Wear and JVM tests.
val rustRoot = file("../shared/rust")
val rustBindings by tasks.registering(Exec::class) {
    workingDir(rustRoot)
    commandLine("bash", "generate.sh")
    inputs.files(
        fileTree(rustRoot) {
            include("src/**/*.rs", "Cargo.*", "build.rs", "generate.sh", "env.sh")
        },
        file("../shared/ummalqura.json"),
    )
    outputs.dir(rustRoot.resolve("target/generated"))
    outputs.file(rustRoot.resolve("target/debug/libmuntathir_core.a"))
    outputs.file(rustRoot.resolve("target/debug/" + System.mapLibraryName("muntathir_core")))
}
val rustAndroid by tasks.registering(Exec::class) {
    workingDir(rustRoot)
    commandLine("bash", "android.sh")
    inputs.files(rustBindings, rustRoot.resolve("android.sh"))
    outputs.dir(rustRoot.resolve("target/jniLibs"))
}
subprojects {
    if (name == "core") {
        tasks.matching { it.name == "compileKotlin" }.configureEach { dependsOn(rustBindings) }
    }
    if (name == "app" || name == "wear") {
        tasks.matching { it.name == "preBuild" }.configureEach { dependsOn(rustAndroid) }
    }
    tasks.withType<Test>().configureEach {
        inputs.files(rustBindings)
        systemProperty("jna.library.path", rustRoot.resolve("target/debug").absolutePath)
    }
}

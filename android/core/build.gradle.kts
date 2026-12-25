import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.kotlin.jvm)
    alias(libs.plugins.kotlin.serialization)
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    sourceSets.main { kotlin.srcDir("../../shared/rust/target/generated/uniffi") }
    compilerOptions.jvmTarget = JvmTarget.JVM_17
}

dependencies {
    compileOnly("net.java.dev.jna:jna:5.17.0")
    testImplementation("net.java.dev.jna:jna:5.17.0")
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.core)
    // CommonMark, like Foundation's cmark-based Markdown, so hadith text renders as on iOS.
    implementation(libs.commonmark)
    implementation(libs.commonmark.strikethrough)
    testImplementation(libs.kotlin.test)
    testImplementation(libs.sqlite.jdbc)
}

// Content shared with the Apple app ships as classpath resources.
tasks.processResources {
    from(rootProject.file("../shared/generated")) { include("events.json") }
}

tasks.test {
    // Fixtures are shared with the Apple tests; see shared/fixtures/README.md.
    val fixtures = rootProject.file("../shared/fixtures")
    inputs.dir(fixtures)
    systemProperty("fixtures", fixtures.absolutePath)
    // Read-only inputs owned by other parts of the repository (bundled Quran DB, production feed).
    val repository = rootProject.file("..")
    inputs.file(repository.resolve("telegram/test/prayer-vectors.csv"))
    inputs.dir(repository.resolve("apple/Muntathir/Resources/Quran"))
    inputs.file(repository.resolve("apple/Muntathir/Resources/quran-surahs.json"))
    inputs.file(repository.resolve("web/public/calendar/corrections-v1.json"))
    inputs.file(repository.resolve("shared/figures/figures.json"))
    inputs.file(repository.resolve("apple/MuntathirTests/figure-example.json"))
    systemProperty("repository", repository.absolutePath)
}

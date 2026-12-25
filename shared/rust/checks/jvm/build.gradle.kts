plugins {
    kotlin("jvm") version "2.4.21"
    application
}
repositories { mavenCentral() }
dependencies { implementation("net.java.dev.jna:jna:5.17.0") }
kotlin.sourceSets.main { kotlin.srcDirs("../../target/generated/uniffi", "src") }
application {
    mainClass.set("CheckKt")
    applicationDefaultJvmArgs = listOf("-Djna.library.path=" + file("../../target/debug").absolutePath)
}

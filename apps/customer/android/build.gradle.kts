allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

// package_info_plus 10.2 tests AGP major instead of the actual built-in
// Kotlin opt-out. Restore its explicit Kotlin plugin for this documented
// temporary AGP9 legacy-DSL compatibility mode.
subprojects {
    if (name == "package_info_plus") {
        val shimVersion = projectDir.parentFile.resolve("pubspec.yaml")
            .readLines().firstOrNull { it.startsWith("version:") }
            ?.substringAfter(":")?.trim()
        check(shimVersion == "10.2.1") {
            "Review the AGP9 Kotlin compatibility shim before changing package_info_plus10.2.1."
        }
        pluginManager.withPlugin("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
}

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

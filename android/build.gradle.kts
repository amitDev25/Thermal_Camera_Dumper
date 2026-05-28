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

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    afterEvaluate {
        val proj = this
        if (proj.plugins.hasPlugin("com.android.library")) {
            proj.extensions.configure<com.android.build.gradle.LibraryExtension>("android") {
                if (namespace == null) {
                    val groupName = proj.group.toString()
                    namespace = if (groupName.isNotEmpty()) groupName else "com.arthenica.ffmpegkit.flutter"
                }
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

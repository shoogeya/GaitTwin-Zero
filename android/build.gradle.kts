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
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Workaround: AGP's release "lintVital" check crashes inside lint's own
// CommentDetector when analysing some third-party Flutter plugin modules
// (camera_android_camerax, image_picker_android). Lint stays enabled for :app;
// only plugin modules skip it. Remove once the upstream lint crash is fixed.
subprojects {
    if (name != "app") {
        tasks.configureEach {
            if (name.startsWith("lintVital")) enabled = false
        }
    }
}

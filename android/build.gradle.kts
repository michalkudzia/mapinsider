allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    description = "Deletes the build directory."
    group = "build"
    delete(rootProject.layout.buildDirectory)
}

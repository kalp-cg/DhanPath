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

    // Work around legacy plugins (like telephony 0.2.0) that do not declare
    // android.namespace and fail with AGP 8+.
    if (name == "telephony") {
        afterEvaluate {
            extensions.findByName("android")?.let { androidExt ->
                val setNamespace = androidExt.javaClass.methods.firstOrNull {
                    it.name == "setNamespace" && it.parameterTypes.contentEquals(arrayOf(String::class.java))
                }
                setNamespace?.invoke(androidExt, "com.shounakmulay.telephony")
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

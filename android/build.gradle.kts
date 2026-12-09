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

    project.plugins.withId("com.android.library") {
        val android = project.extensions.findByType(com.android.build.api.dsl.LibraryExtension::class.java)
        if (android != null && android.namespace == null) {
            android.namespace = when (project.name) {
                "telephony" -> "com.shounakmulay.telephony"
                else -> "com.dhanpath.plugin.${project.name.replace('-', '_')}"
            }
        }
        if (project.name != "app" && android != null) {
            project.extensions
                .findByType(com.android.build.api.variant.LibraryAndroidComponentsExtension::class.java)
                ?.finalizeDsl { ext ->
                    if ((ext.compileSdk ?: 0) < 36) {
                        ext.compileSdk = 36
                    }
                }
            project.tasks.withType(org.jetbrains.kotlin.gradle.tasks.KotlinCompile::class.java).configureEach {
                val compat = android.compileOptions.targetCompatibility
                compilerOptions.jvmTarget.set(
                    when (compat) {
                        JavaVersion.VERSION_17 -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
                        JavaVersion.VERSION_1_8 -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_1_8
                        else -> org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
                    }
                )
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

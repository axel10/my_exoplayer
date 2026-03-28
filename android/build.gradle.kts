plugins {
    id("com.android.library")
    id("kotlin-android")
}

group = "com.example.my_exoplayer"
version = "1.0-SNAPSHOT"

android {
    namespace = "com.example.my_exoplayer"

    // Use compileSdk from the Flutter SDK when possible, or a reasonable default
    compileSdk = 35 

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
        }
    }

//    defaultConfig {
//        minSdk = 24
//        externalNativeBuild {
//            cmake {
//                cppFlags("")
//            }
//        }
//    }

    externalNativeBuild {
        cmake {
            path("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    defaultConfig {
        namespace = "com.example.my_exoplayer"
        minSdk = 24

        externalNativeBuild {
            cmake {
                // 开启 NEON
                arguments("-DANDROID_ARM_NEON=ON")
                // 移除 "-mfpu=neon" 和 "-mfloat-abi=softfp"
                cppFlags("")
            }
        }
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all {
                it.useJUnitPlatform()
                it.outputs.upToDateWhen { false }
                it.testLogging {
                    events("passed", "skipped", "failed", "standardOut", "standardError")
                    showStandardStreams = true
                }
            }
        }
    }
}

dependencies {
    val media3_version = "1.9.3" // Please check Google Maven for the latest version

    // Core playback engine
    implementation("androidx.media3:media3-exoplayer:$media3_version")

    // UI Components (e.g. PlayerView, control panels)
    implementation("androidx.media3:media3-ui:$media3_version")

    // Base common classes
    implementation("androidx.media3:media3-common:$media3_version")

    implementation("com.github.wendykierp:JTransforms:3.2")
    implementation("com.github.lincollincol:Amplituda:2.3.1")

    testImplementation("org.jetbrains.kotlin:kotlin-test")
    testImplementation("org.mockito:mockito-core:5.0.0")
}

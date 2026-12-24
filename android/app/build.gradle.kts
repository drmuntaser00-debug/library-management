plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.library_management"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.example.library_management"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            // مفتاح توقيع ثابت مستقر داخل الريبو (android/app/release.p12) عشان
            // كل بناء من GitHub Actions يطلع بنفس التوقيع وتحديث التطبيق يتثبت فوق القديم.
            // يمكن استبداله لاحقاً عبر GitHub Secrets (شوف docs/RELEASE_SIGNING.md).
            val keystoreFile = file("release.p12")
            require(keystoreFile.exists()) {
                "Missing release keystore: android/app/release.p12 (see docs/RELEASE_SIGNING.md)"
            }
            storeFile = keystoreFile
            storeType = "PKCS12"
            storePassword = System.getenv("KEYSTORE_PASSWORD")?.takeIf { it.isNotBlank() } ?: "library123"
            keyAlias = System.getenv("KEY_ALIAS")?.takeIf { it.isNotBlank() } ?: "library"
            keyPassword = System.getenv("KEY_PASSWORD")?.takeIf { it.isNotBlank() } ?: "library123"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // FileProvider لمشاركة ملف تحديث APK مع مثبّت النظام
    implementation("androidx.core:core-ktx:1.13.1")
}

import java.security.KeyStore
import java.security.MessageDigest

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// La stessa chiave delle versioni già installate: altrimenti Android rifiuta l'aggiornamento.
// Il keystore NON va salvato in questo repository. Vedi README.md.
val personalKeystore = file(
    System.getenv("CRYPTO_PORTFOLIO_KEYSTORE")?.takeIf { it.isNotBlank() }
        ?: "${System.getProperty("user.home")}/.android/debug.keystore"
)
val expectedCertificateSha256 = "2df2f78626e857299ccc9ae54aecabe39d163a5e5280b5737306a293f6417093"

android {
    namespace = "it.steppiiy.cryptoportfolio"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "it.steppiiy.cryptoportfolio"
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("personal") {
            storeFile = personalKeystore
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
        getByName("debug") {
            storeFile = personalKeystore
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("personal")
        }
    }
}

flutter {
    source = "../.."
}

// Controlla sempre la chiave, anche se alcune attività Gradle risultano già aggiornate.
if (gradle.startParameter.taskNames.none { it.contains("clean") } ||
    gradle.startParameter.taskNames.any { !it.contains("clean") }) {
    val help = "Recupera segreti/emergenze-fvg-app-keys/debug.keystore dal repository privato " +
        "steppiiy/recap-bot-grok e copialo in ~/.android/debug.keystore, oppure imposta " +
        "CRYPTO_PORTFOLIO_KEYSTORE. Vedi README.md."
    if (!personalKeystore.isFile) {
        throw GradleException("Keystore di firma non trovato: $personalKeystore. $help")
    }
    val fingerprint = try {
        val ks = KeyStore.getInstance(personalKeystore, "android".toCharArray())
        val cert = ks.getCertificate("androiddebugkey")
            ?: throw IllegalStateException("alias androiddebugkey assente")
        MessageDigest.getInstance("SHA-256").digest(cert.encoded)
            .joinToString("") { "%02x".format(it.toInt() and 0xff) }
    } catch (e: Exception) {
        throw GradleException("Impossibile leggere il keystore di firma: $personalKeystore. $help", e)
    }
    if (fingerprint != expectedCertificateSha256) {
        throw GradleException(
            "Il keystore $personalKeystore ha un certificato diverso (SHA-256 $fingerprint). " +
            "Atteso: $expectedCertificateSha256. $help"
        )
    }
}

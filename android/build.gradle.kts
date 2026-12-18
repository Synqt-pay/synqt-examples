val synqtCard = gradle.extra["synqt.card"] as Boolean // set in settings.gradle.kts from synqt.card
val synqtCore = gradle.extra["synqt.core"] as Boolean // core only, no UI package; set in settings.gradle.kts from synqt.core

plugins {
    alias(libs.plugins.android.application)
}

android {
    namespace = "com.synqt.demo"
    compileSdk = 37
    defaultConfig {
        applicationId = "com.synqt.demo"
        minSdk = 24
        targetSdk = 37
    }
    if (synqtCard) {
        // Card mode: one app, three flavours stacked. core (the SDK's core package alone), base (plus the UI package,
        // the payment sheet) and card (plus the private card add-on, for PCI DSS compliant merchants).
        flavorDimensions += "edition"
        productFlavors {
            create("core") { dimension = "edition" }
            create("base") { dimension = "edition" }
            create("card") { dimension = "edition" }
        }
        sourceSets["base"].kotlin.directories += "src/ui/kotlin" // UI edition code, shared by base and card
        sourceSets["card"].kotlin.directories += "src/ui/kotlin"
    } else if (synqtCore) {
        sourceSets["main"].kotlin.directories += "src/core/kotlin" // the core edition alone, with no flavours
    } else {
        sourceSets["main"].kotlin.directories += listOf("src/base/kotlin", "src/ui/kotlin") // the UI edition, with no flavours
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    // The SDK packages. Core makes the API calls and works alone. UI adds the payment sheet and brings core; card adds
    // CARD to the sheet and brings UI. The core edition leaves UI out entirely.
    // With synqt.local=true, settings.gradle.kts builds them from the checkouts instead.
    implementation("com.synqt:synqt-android-core:0.1.0") // models and API client (Payin, Synqt, Money, PaymentOption)
    if (synqtCard) {
        "baseImplementation"("com.synqt:synqt-android-ui:0.1.0") // payment sheet and Payment Web App view (presentPaymentSheet, presentPaymentApp)
        "cardImplementation"("com.synqt:synqt-android-ui:0.1.0") // the same UI package, which the card add-on needs too
        "cardImplementation"("com.synqt:synqt-android-card:0.1.0") // card fields, private (SynqtCard.enable)
    } else if (!synqtCore) {
        implementation("com.synqt:synqt-android-ui:0.1.0") // payment sheet and Payment Web App view (presentPaymentSheet, presentPaymentApp)
    }
    implementation(libs.androidx.activity) // ComponentActivity, which keeps the ViewModel through a rebuild
    implementation(libs.androidx.lifecycle.viewmodel.ktx) // viewModelScope
    implementation(libs.kotlinx.coroutines.android)
    testImplementation(libs.junit)
    testImplementation(libs.json) // android.jar's org.json is a stub in local unit tests
}

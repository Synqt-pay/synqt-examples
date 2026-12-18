package com.synqt.demo

// synqt-android-card: the card fields, added on top of the UI package.
import com.synqt.sdk.card.SynqtCard

/** The card variant adds CARD to the sheet, as a PCI DSS compliant merchant's app would when it starts. */
internal fun enableAddons() = SynqtCard.enable()

package us.tonystone.agneta

import android.nfc.tech.IsoDep

/** A security key held to the phone. The vault code sends its APDUs through exchange, by that name. */
class KeyCard(private val tag: IsoDep) {
    fun exchange(apdu: ByteArray): ByteArray = tag.transceive(apdu)
}

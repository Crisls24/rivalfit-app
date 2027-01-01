package com.rivalfit.rivalfit

import android.app.Activity
import android.app.AlertDialog
import android.os.Bundle

class StepsPrivacyActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AlertDialog.Builder(this)
            .setTitle("Privacidad de tus pasos")
            .setMessage(
                "Retaly lee de Health Connect tus pasos de hoy y de días anteriores para " +
                    "mostrarlos en Entrenar y en Perfil. Se consultan en tu teléfono, no se envían " +
                    "a nuestro servidor ni cuentan para el ranking. Puedes retirar el permiso en " +
                    "Health Connect.",
            )
            .setPositiveButton("Cerrar") { _, _ -> finish() }
            .setOnCancelListener { finish() }
            .show()
    }
}

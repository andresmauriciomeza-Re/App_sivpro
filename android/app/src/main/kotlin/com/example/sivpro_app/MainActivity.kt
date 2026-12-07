package com.example.sivpro_app

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private var tonoCampana: Ringtone? = null
    private val visorPdf = Executors.newSingleThreadExecutor()
    private var solicitudDestino: MethodChannel.Result? = null
    private var destinoComprobante: Uri? = null
    private val elegirDestinoComprobante = 3845

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configurarComprobantes(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sivpro/campana_notificaciones")
            .setMethodCallHandler { call, result ->
                if (call.method != "sonar") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val audio = getSystemService(AUDIO_SERVICE) as AudioManager
                if (audio.ringerMode == AudioManager.RINGER_MODE_NORMAL &&
                    audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION) > 0
                ) {
                    val uri = RingtoneManager.getActualDefaultRingtoneUri(
                        this, RingtoneManager.TYPE_NOTIFICATION
                    )
                    if (uri != null) {
                        tonoCampana?.stop()
                        tonoCampana = RingtoneManager.getRingtone(this, uri)?.apply {
                            audioAttributes = AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build()
                            play()
                        }
                    }
                }
                result.success(null)
            }
    }

    private fun configurarComprobantes(engine: FlutterEngine) {
        // Retira temporales propios si Android terminó el proceso durante la lectura.
        visorPdf.execute {
            cacheDir.listFiles()?.filter {
                it.isFile && it.name.startsWith("sivpro-comprobante-") && it.name.endsWith(".pdf")
            }?.forEach { it.delete() }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "sivpro/comprobantes")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "elegirDestino" -> {
                        elegirDestino(call.argument("mime"), call.argument("nombre"), result)
                        return@setMethodCallHandler
                    }
                    "escribirDestino" -> {
                        escribirDestino(call.arguments as? ByteArray, result)
                        return@setMethodCallHandler
                    }
                    "limpiarDestino" -> {
                        destinoComprobante = null
                        result.success(null)
                        return@setMethodCallHandler
                    }
                }
                if (call.method != "pagina") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                val pagina = call.argument<Int>("pagina")
                if (bytes == null || bytes.isEmpty() || bytes.size > 5 * 1024 * 1024 || pagina == null || pagina < 0) {
                    result.error("PDF_INVALIDO", "No se pudo mostrar el PDF.", null)
                    return@setMethodCallHandler
                }
                visorPdf.execute {
                    try {
                        val imagen = renderizarPagina(bytes, pagina)
                        runOnUiThread { result.success(imagen) }
                    } catch (_: Exception) {
                        runOnUiThread { result.error("PDF_INVALIDO", "No se pudo mostrar el PDF.", null) }
                    }
                }
            }
    }

    private fun elegirDestino(mime: String?, nombre: String?, respuesta: MethodChannel.Result) {
        if (solicitudDestino != null || mime !in setOf("application/pdf", "image/jpeg", "image/png", "image/webp")) {
            respuesta.error("DESTINO_INVALIDO", "No se pudo elegir dónde guardar el comprobante.", null)
            return
        }
        destinoComprobante = null
        val intento = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mime
            putExtra(Intent.EXTRA_TITLE, nombre)
        }
        solicitudDestino = respuesta
        try {
            startActivityForResult(intento, elegirDestinoComprobante)
        } catch (_: Exception) {
            solicitudDestino = null
            respuesta.error("DESTINO_INVALIDO", "No se pudo elegir dónde guardar el comprobante.", null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != elegirDestinoComprobante) return
        val resultado = solicitudDestino ?: return
        solicitudDestino = null
        destinoComprobante = if (resultCode == RESULT_OK) data?.data?.takeIf { it.scheme == "content" } else null
        resultado.success(destinoComprobante != null)
    }

    private fun escribirDestino(bytes: ByteArray?, respuesta: MethodChannel.Result) {
        val destino = destinoComprobante
        destinoComprobante = null
        if (destino == null || bytes == null || bytes.isEmpty() || bytes.size > 5 * 1024 * 1024) {
            respuesta.error("DESTINO_INVALIDO", "No se pudo guardar el comprobante.", null)
            return
        }
        visorPdf.execute {
            try {
                requireNotNull(contentResolver.openOutputStream(destino, "w")).use { it.write(bytes) }
                runOnUiThread { respuesta.success(null) }
            } catch (_: Exception) {
                runOnUiThread { respuesta.error("GUARDADO_FALLIDO", "No se pudo guardar el comprobante.", null) }
            }
        }
    }

    private fun renderizarPagina(bytes: ByteArray, numero: Int): Map<String, Any> {
        val archivo = File.createTempFile("sivpro-comprobante-", ".pdf", cacheDir)
        try {
            archivo.writeBytes(bytes)
            val descriptor = ParcelFileDescriptor.open(archivo, ParcelFileDescriptor.MODE_READ_ONLY)
            // PdfRenderer toma posesión del descriptor tras construirse.
            val renderizador = try {
                PdfRenderer(descriptor)
            } catch (error: Exception) {
                descriptor.close()
                throw error
            }
            archivo.delete()
            return renderizador.use { pdf ->
                require(numero < pdf.pageCount)
                pdf.openPage(numero).use { pagina ->
                    val escala = 1440f / max(pagina.width, pagina.height)
                    val ancho = max(1, (pagina.width * escala).roundToInt())
                    val alto = max(1, (pagina.height * escala).roundToInt())
                    val bitmap = Bitmap.createBitmap(ancho, alto, Bitmap.Config.ARGB_8888)
                    try {
                        bitmap.eraseColor(Color.WHITE)
                        pagina.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        val salida = ByteArrayOutputStream()
                        check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, salida))
                        mapOf("bytes" to salida.toByteArray(), "paginas" to pdf.pageCount)
                    } finally {
                        bitmap.recycle()
                    }
                }
            }
        } finally {
            archivo.delete()
        }
    }

    override fun onDestroy() {
        visorPdf.shutdownNow()
        super.onDestroy()
    }

    override fun onPause() {
        tonoCampana?.stop()
        tonoCampana = null
        super.onPause()
    }
}

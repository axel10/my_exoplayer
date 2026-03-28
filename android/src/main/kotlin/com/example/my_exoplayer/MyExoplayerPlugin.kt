package com.example.my_exoplayer

import android.content.Context
import android.net.Uri
import android.media.audiofx.Equalizer
import android.media.audiofx.BassBoost
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.util.EventLogger
import com.linc.amplituda.Amplituda

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

@UnstableApi
/** MyExoplayerPlugin */
class MyExoplayerPlugin : FlutterPlugin, MethodCallHandler {
    companion object {
        private var instance: MyExoplayerPlugin? = null
        private var player: ExoPlayer? = null
        private var fftProcessor: FFTAudioProcessor? = null
        private var cppEqualizerProcessor: CppEqualizerProcessor? = null
        private var equalizer: Equalizer? = null
        private var bassBoost: BassBoost? = null

        init {
            System.loadLibrary("my_exoplayer")
        }

        private val playerListener = object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_READY) {
                    instance?.ensureAudioEffects()
                }
                sendPlayerState()
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                sendPlayerState()
            }

            override fun onPositionDiscontinuity(
                oldPosition: Player.PositionInfo,
                newPosition: Player.PositionInfo,
                reason: Int
            ) {
                sendPlayerState()
            }
        }

        private fun sendPlayerState() {
            val p = player ?: return
            val inst = instance ?: return
            val duration = p.duration
            val clampedDuration = if (duration < 0) 0L else duration
            
            val stateMap = mapOf(
                "state" to when (p.playbackState) {
                    Player.STATE_IDLE -> "IDLE"
                    Player.STATE_BUFFERING -> "BUFFERING"
                    Player.STATE_READY -> "READY"
                    Player.STATE_ENDED -> "ENDED"
                    else -> "UNKNOWN"
                },
                "isPlaying" to p.isPlaying,
                "duration" to clampedDuration,
                "position" to p.currentPosition
            )
            inst.channel.invokeMethod("onPlayerStateChanged", stateMap)
        }
    }

    private lateinit var channel: MethodChannel
    private var context: Context? = null
    private var amplituda: Amplituda? = null

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        instance = this
        context = flutterPluginBinding.applicationContext
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "my_exoplayer")
        channel.setMethodCallHandler(this)
        
        amplituda = Amplituda(context)
        setupPlayer()
    }

    @OptIn(UnstableApi::class)
    private fun setupPlayer() {
        val safeContext = context ?: return
        
        if (player != null) {
            // Re-attach listeners and sync state
            attachListeners()
            sendPlayerState()
            return
        }

        fftProcessor = FFTAudioProcessor(1024)
        cppEqualizerProcessor = CppEqualizerProcessor()

        val renderersFactory = object : DefaultRenderersFactory(safeContext) {
            override fun buildAudioSink(
                context: Context,
                enableFloatOutput: Boolean,
                enableAudioTrackPlaybackParams: Boolean
            ): AudioSink? {
                return DefaultAudioSink.Builder(context)
                    .setAudioProcessors(arrayOf(cppEqualizerProcessor!!, fftProcessor!!))
                    .build()
            }
        }

        val audioAttributes = androidx.media3.common.AudioAttributes.Builder()
            .setUsage(androidx.media3.common.C.USAGE_MEDIA)
            .setContentType(androidx.media3.common.C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()

        player = ExoPlayer.Builder(safeContext, renderersFactory)
            .setAudioAttributes(audioAttributes, true) // true to handle audio focus automatically
            .build()
        
        player?.addAnalyticsListener(EventLogger())
        
        // Initialize processors with 10 bands by default
        cppEqualizerProcessor?.setNumBands(10)

        attachListeners()
    }

    private fun attachListeners() {
        player?.removeListener(playerListener)
        player?.addListener(playerListener)
    }

    private fun ensureAudioEffects() {
        val sessionId = player?.audioSessionId ?: 0
        if (sessionId != 0 && (equalizer == null || equalizer?.id != sessionId)) {
            try {
                equalizer?.release()
                bassBoost?.release()
                
                equalizer = Equalizer(0, sessionId)
                bassBoost = BassBoost(0, sessionId)
                
                // Keep current state if we are recreating
                // For now just enable them
                // equalizer?.enabled = true
                // bassBoost?.enabled = true
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    private external fun sayHelloFromCpp()
    private external fun nativeSetBandGain(index: Int, gainDb: Float)
    private external fun nativeSetPreAmp(gainDb: Float)

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "load" -> {
                val url = call.argument<String>("url")
                if (url != null) {
                    val mediaItem = MediaItem.fromUri(Uri.parse(url))
                    player?.setMediaItem(mediaItem)
                    player?.playWhenReady = false // Ensure it doesn't auto-play
                    player?.prepare()
                    result.success(null)
                } else {
                    result.error("INVALID_ARGUMENT", "URL is null", null)
                }
            }
            "play" -> {
                player?.play()
                result.success(null)
            }
            "pause" -> {
                player?.pause()
                result.success(null)
            }
            "seek" -> {
                val positionMs = call.argument<Int>("position")?.toLong() ?: 0L
                player?.seekTo(positionMs)
                result.success(null)
            }
            "setVolume" -> {
                val volume = call.argument<Double>("volume")?.toFloat() ?: 1.0f
                player?.volume = volume
                result.success(null)
            }
            "getLatestFft" -> {
                val magnitudes = fftProcessor?.getLatestMagnitudes()
                if (magnitudes != null) {
                    result.success(magnitudes.toList())
                } else {
                    result.success(listOf<Float>())
                }
            }
            "getCurrentPosition" -> {
                val pos = player?.currentPosition ?: 0L
                result.success(if (pos < 0) 0L else pos)
            }
            "getDuration" -> {
                val duration = player?.duration ?: 0L
                result.success(if (duration < 0) 0L else duration)
            }
            "getWaveform" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("INVALID_ARGUMENT", "Path is null", null)
                    return
                }
                amplituda?.processAudio(path)?.get({ amplitudaResult ->
                    result.success(amplitudaResult.amplitudesAsList())
                }, { exception ->
                    result.error("AMPLITUDA_ERROR", exception.message, null)
                })
            }
            "setEqualizerConfig" -> {
                ensureAudioEffects()
                val eq = equalizer
                val bb = bassBoost
                if (eq == null || bb == null) {
                    result.error("EFFECT_ERROR", "Equalizer not initialized", null)
                    return
                }

                val enabled = call.argument<Boolean>("enabled") ?: false
                val bandGains = call.argument<List<Double>>("bandGains")
                val bassBoostDb = call.argument<Double>("bassBoostDb") ?: 0.0

                eq.enabled = enabled
                bb.enabled = enabled

                if (bandGains != null) {
                    val numBands = eq.numberOfBands.toInt()
                    for (i in 0 until numBands) {
                        if (i < bandGains.size) {
                            // Android Equalizer uses millibels (1/100 of a decibel)
                            val level = (bandGains[i] * 100).toInt().toShort()
                            val range = eq.bandLevelRange
                            val clampedLevel = if (level < range[0]) range[0] else if (level > range[1]) range[1] else level
                            eq.setBandLevel(i.toShort(), clampedLevel)
                        }
                    }
                }

                // BassBoost strength is 0-1000
                // Assuming bassBoostDb is in dB, we might need a mapping. 
                // Simple mapping: 0-15dB -> 0-1000 strength
                val strength = (bassBoostDb * 1000 / 15.0).toInt().coerceIn(0, 1000).toShort()
                bb.setStrength(strength)

                result.success(null)
            }
            "setCppEqualizerConfig" -> {
                val bandGains = call.argument<List<Double>>("bandGains")
                if (bandGains != null) {
                    for (i in 0 until bandGains.size) {
                        nativeSetBandGain(i, bandGains[i].toFloat())
                    }
                }
                result.success(null)
            }
            "setCppEqualizerPreAmp" -> {
                val gainDb = call.argument<Double>("gainDb")?.toFloat() ?: 0f
                nativeSetPreAmp(gainDb)
                result.success(null)
            }
            "setCppEqualizerBandCount" -> {
                val count = call.argument<Int>("count") ?: 10
                cppEqualizerProcessor?.setNumBands(count)
                result.success(null)
            }
            "setCppEqualizerEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                cppEqualizerProcessor?.setEnabled(enabled)
                
                // If C++ EQ is enabled, disable system EQ to avoid double processing
                if (enabled) {
                    equalizer?.enabled = false
                    bassBoost?.enabled = false
                }
                
                result.success(null)
            }
            "getSystemEqualizerParams" -> {
                ensureAudioEffects()
                val eq = equalizer
                if (eq == null) {
                    result.error("EFFECT_ERROR", "Equalizer not initialized", null)
                    return
                }
                
                val numBands = eq.numberOfBands.toInt()
                val frequencies = mutableListOf<Int>()
                for (i in 0 until numBands) {
                    frequencies.add(eq.getCenterFreq(i.toShort()))
                }
                
                val range = eq.bandLevelRange
                val params = mapOf(
                    "numBands" to numBands,
                    "frequencies" to frequencies,
                    "minLevel" to range[0].toInt(),
                    "maxLevel" to range[1].toInt()
                )
                result.success(params)
            }
            "dispose" -> {
                releasePlayer()
                result.success(null)
            }
            "sayHello" -> {
                sayHelloFromCpp()
                result.success(null)
            }
            else -> {
                result.notImplemented()
            }
        }
    }

    private fun releasePlayer() {
        player?.release()
        player = null
        fftProcessor = null
        equalizer?.release()
        equalizer = null
        bassBoost?.release()
        bassBoost = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        // We DON'T releasePlayer() here, because we want it to survive activity reconstruction.
        // It will be cleaned up if the process actually dies.
        instance = null
        amplituda = null
        context = null
    }
}

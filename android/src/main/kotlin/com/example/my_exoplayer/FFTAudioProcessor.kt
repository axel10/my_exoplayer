package com.example.my_exoplayer
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.AudioProcessor.AudioFormat
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import org.jtransforms.fft.FloatFFT_1D
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.sqrt

/**
 * An AudioProcessor that calculates FFT on the PCM audio data.
 */
@UnstableApi
class FFTAudioProcessor(private val fftSize: Int = 1024) : BaseAudioProcessor() {

    private val fft = FloatFFT_1D(fftSize.toLong())
    private val fftBuffer = FloatArray(fftSize * 2) // Real and Imaginary parts
    private val window = FloatArray(fftSize)
    
    // Thread-safe storage for the latest magnitude spectrum
    private val latestMagnitudes = AtomicReference<FloatArray>(FloatArray(fftSize / 2))

    init {
        // Pre-calculate Hanning window
        for (i in 0 until fftSize) {
            window[i] = (0.5 * (1.0 - Math.cos(2.0 * Math.PI * i / (fftSize - 1)))).toFloat()
        }
    }

    override fun onConfigure(inputAudioFormat: AudioFormat): AudioFormat {
        if (inputAudioFormat.encoding != C.ENCODING_PCM_16BIT) {
            throw AudioProcessor.UnhandledAudioFormatException(inputAudioFormat)
        }
        // We handle 16-bit PCM and return the same format
        return inputAudioFormat
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        if (!inputBuffer.hasRemaining()) return

        val remaining = inputBuffer.remaining()
        // We only process if we have enough data for one FFT frame
        // PCM 16-bit is 2 bytes per sample. For Stereo, it's 4 bytes per frame.
        val bytesPerFrame = 2 * inputAudioFormat.channelCount
        
        // Simple implementation: just take the latest chunk of data
        // For better results, we should use a sliding window/circular buffer
        if (remaining >= fftSize * bytesPerFrame) {
            val shortBuffer = inputBuffer.asShortBuffer()
            
            for (i in 0 until fftSize) {
                // Mix channels to mono for visualization
                var sum = 0f
                for (c in 0 until inputAudioFormat.channelCount) {
                    if (shortBuffer.hasRemaining()) {
                        sum += shortBuffer.get().toFloat()
                    }
                }
                fftBuffer[i] = (sum / inputAudioFormat.channelCount) * window[i]
                fftBuffer[fftSize + i] = 0f // Imaginary part
            }
            
            // Perform in-place FFT
            // JTransforms FloatFFT_1D.realForwardFull produces [r0, i0, r1, i1, ...]
            fft.realForwardFull(fftBuffer)
            
            val magnitudes = FloatArray(fftSize / 2)
            for (i in 0 until fftSize / 2) {
                val real = fftBuffer[2 * i]
                val imag = fftBuffer[2 * i + 1]
                // Magnitude calculation
                magnitudes[i] = sqrt(real * real + imag * imag) / fftSize
            }
            
            latestMagnitudes.set(magnitudes)
        }

        // Pass through the original buffer
        val outputBuffer = replaceOutputBuffer(inputBuffer.remaining())
        outputBuffer.put(inputBuffer)
        outputBuffer.flip()
    }

    fun getLatestMagnitudes(): FloatArray {
        return latestMagnitudes.get()
    }
}

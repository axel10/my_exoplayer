#include "EqualizerEngine.h"
#include <cmath>
#include <algorithm>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

BiquadFilter::BiquadFilter() : b0(1.0f), b1(0.0f), b2(0.0f), a1(0.0f), a2(0.0f) {}

void BiquadFilter::setPeaking(float frequency, float sampleRate, float gainDb, float Q) {
    float A = std::pow(10.0f, gainDb / 40.0f);
    float omega = 2.0f * (float)M_PI * frequency / sampleRate;
    float sn = std::sin(omega);
    float cs = std::cos(omega);
    float alpha = sn / (2.0f * Q);

    float b0_raw = 1.0f + alpha * A;
    float b1_raw = -2.0f * cs;
    float b2_raw = 1.0f - alpha * A;
    float a0_raw = 1.0f + alpha / A;
    float a1_raw = -2.0f * cs;
    float a2_raw = 1.0f - alpha / A;

    b0 = b0_raw / a0_raw;
    b1 = b1_raw / a0_raw;
    b2 = b2_raw / a0_raw;
    a1 = a1_raw / a0_raw;
    a2 = a2_raw / a0_raw;
}

void BiquadFilter::updateZ(int channels) {
    if (z1.size() != (size_t)channels) {
        z1.assign(channels, 0.0f);
        z2.assign(channels, 0.0f);
    }
}

void BiquadFilter::process(float* buffer, int numSamples, int channels) {
    updateZ(channels);
    for (int i = 0; i < numSamples; ++i) {
        for (int c = 0; c < channels; ++c) {
            float in = buffer[i * channels + c];
            float out = b0 * in + z1[c];
            z1[c] = b1 * in - a1 * out + z2[c];
            z2[c] = b2 * in - a2 * out;
            buffer[i * channels + c] = out;
        }
    }
}

EqualizerEngine::EqualizerEngine() : mSampleRate(44100.0f), mPreAmpLinear(1.0f) {}

void EqualizerEngine::init(int numBands, float sampleRate) {
    std::lock_guard<std::mutex> lock(mBandMutex);
    mSampleRate = sampleRate;
    mBands.clear();
    
    // Default 10-band frequencies if numBands is 10
    float defaultFrequencies[] = {31.25, 62.5, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0};
    
    for (int i = 0; i < numBands; ++i) {
        float freq;
        if (numBands == 10) {
             freq = defaultFrequencies[i];
        } else {
             // Logarithmic distribution between 31.25Hz and 16000Hz
             float minFreq = 31.25f;
             float maxFreq = 16000.0f;
             freq = minFreq * std::pow(maxFreq / minFreq, (float)i / (numBands - 1));
        }
        EqualizerBand band;
        band.frequency = freq;
        band.gainDb = 0.0f;
        band.Q = 1.41f; // Standard Q
        band.filter.setPeaking(band.frequency, mSampleRate, band.gainDb, band.Q);
        mBands.push_back(band);
    }
}

void EqualizerEngine::setBandGain(int index, float gainDb) {
    std::lock_guard<std::mutex> lock(mBandMutex);
    if (index >= 0 && index < (int)mBands.size()) {
        mBands[index].gainDb = gainDb;
        updateBandFilter(index);
    }
}

void EqualizerEngine::setBandFrequency(int index, float frequency) {
    if (index >= 0 && index < (int)mBands.size()) {
        mBands[index].frequency = frequency;
        updateBandFilter(index);
    }
}

void EqualizerEngine::setBandQ(int index, float Q) {
    if (index >= 0 && index < (int)mBands.size()) {
        mBands[index].Q = Q;
        updateBandFilter(index);
    }
}

void EqualizerEngine::updateBandFilter(int index) {
    mBands[index].filter.setPeaking(mBands[index].frequency, mSampleRate, mBands[index].gainDb, mBands[index].Q);
}

void EqualizerEngine::setPreAmp(float gainDb) {
    std::lock_guard<std::mutex> lock(mBandMutex);
    mPreAmpLinear = std::pow(10.0f, gainDb / 20.0f);
}

void EqualizerEngine::process(float* buffer, int numSamples, int channels) {
    std::lock_guard<std::mutex> lock(mBandMutex);

    // Apply Pre-Amp first
    int totalSamples = numSamples * channels;
    for (int i = 0; i < totalSamples; ++i) {
        buffer[i] *= mPreAmpLinear;
    }

    for (auto& band : mBands) {
        band.filter.process(buffer, numSamples, channels);
    }

    // 防止破音 (Soft Limiter)
    // 软限制器：在 0.8 范围内保持线性，超过 0.8 时使用平滑的过渡曲线约束在 [-1.0, 1.0] 的安全范围内
    for (int i = 0; i < totalSamples; ++i) {
        float x = buffer[i];
        float abs_x = std::abs(x);
        
        if (abs_x <= 0.8f) {
            // Linear region up to 0.8
            continue; 
        } else {
            // Soft-knee limiting for the remaining region above 0.8
            float diff = abs_x - 0.8f;
            // The mapping function below asymptotically approaches 1.0 as diff approaches infinity
            // For a smooth roll-off mapping starting at 0.8: max value = 0.8 + 0.2 = 1.0
            float shaped = 0.8f + diff / (1.0f + diff / 0.2f);
            buffer[i] = (x > 0.0f) ? shaped : -shaped;
        }
    }
}

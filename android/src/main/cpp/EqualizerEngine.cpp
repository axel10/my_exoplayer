#include "EqualizerEngine.h"
#include <cmath>
#include <algorithm>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

BiquadFilter::BiquadFilter() : b0(1.0), b1(0.0), b2(0.0), a1(0.0), a2(0.0) {}

void BiquadFilter::prepare(int channels) {
    if (z1.size() != (size_t)channels) {
        z1.assign(channels, 0.0);
        z2.assign(channels, 0.0);
    }
}


void BiquadFilter::setPeaking(float frequency, float sampleRate, float gainDb, float Q) {
    double A = std::pow(10.0, (double)gainDb / 40.0);
    double omega = 2.0 * M_PI * (double)frequency / (double)sampleRate;
    double sn = std::sin(omega);
    double cs = std::cos(omega);
    double alpha = sn / (2.0 * (double)Q);

    double b0_raw = 1.0 + alpha * A;
    double b1_raw = -2.0 * cs;
    double b2_raw = 1.0 - alpha * A;
    double a0_raw = 1.0 + alpha / A;
    double a1_raw = -2.0 * cs;
    double a2_raw = 1.0 - alpha / A;

    b0 = b0_raw / a0_raw;
    b1 = b1_raw / a0_raw;
    b2 = b2_raw / a0_raw;
    a1 = a1_raw / a0_raw;
    a2 = a2_raw / a0_raw;
}


void BiquadFilter::process(float* buffer, int numSamples, int channels) {
    // prepare() should have been called outside. If not, we do a quick check (not ideal but safe)
    if (z1.size() != (size_t)channels) {
        prepare(channels);
    }

    for (int i = 0; i < numSamples; ++i) {
        for (int c = 0; c < channels; ++c) {
            double in = (double)buffer[i * channels + c];
            double out = b0 * in + z1[c];
            z1[c] = b1 * in - a1 * out + z2[c];
            z2[c] = b2 * in - a2 * out;
            buffer[i * channels + c] = (float)out;
        }
    }
}


EqualizerEngine::EqualizerEngine() : mSampleRate(44100.0f), mPreAmpLinear(1.0f) {}

void EqualizerEngine::init(int numBands, float sampleRate, int channels) {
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
        band.filter.prepare(channels);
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

    // 1. 自动计算补偿增益 (Auto Gain Staging)
    // 找出最大正增益，并进行补偿以维持 Headroom
    float maxBoostDb = 0.0f;
    for (const auto& band : mBands) {
        if (band.gainDb > 0) {
            // 经验法则：补偿最大增益的一半，或者全部。
            // 这里我们采用最安全的方式：补偿全部最大增益。
            maxBoostDb = std::max(maxBoostDb, band.gainDb);
        }
    }
    float autoMakeupGainLinear = std::pow(10.0f, -maxBoostDb / 20.0f);
    float totalGain = mPreAmpLinear * autoMakeupGainLinear;

    // 2. 应用 Pre-Amp 和 补偿增益
    int totalSamples = numSamples * channels;
    if (totalGain != 1.0f) {
        for (int i = 0; i < totalSamples; ++i) {
            buffer[i] *= totalGain;
        }
    }

    // 3. 滤波器处理
    for (auto& band : mBands) {
        band.filter.process(buffer, numSamples, channels);
    }

    // 4. 改进的软限制器和安全 Hard Clip
    for (int i = 0; i < totalSamples; ++i) {
        float x = buffer[i];
        float abs_x = std::abs(x);
        
        if (abs_x > 0.8f) {
            // Soft-knee limiting for the region above 0.8
            float diff = abs_x - 0.8f;
            float shaped = 0.8f + diff / (1.0f + diff / 0.15f); // 稍微更激进的限制到 0.95 左右
            x = (x > 0.0f) ? shaped : -shaped;
        }
        
        // 最终强制截断，确保绝对不会超过 1.0 (Hard Clamp)
        buffer[i] = std::max(-1.0f, std::min(1.0f, x));
    }
}

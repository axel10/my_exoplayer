#ifndef EQUALIZER_ENGINE_H
#define EQUALIZER_ENGINE_H

#include <vector>
#include <cmath>
#include <mutex>

enum FilterType {
    PEAKING,
    LOW_SHELF,
    HIGH_SHELF
};

struct BiquadCoefficients {
    float b0, b1, b2, a1, a2;
};

class BiquadFilter {
public:
    BiquadFilter();
    void setPeaking(float frequency, float sampleRate, float gainDb, float Q);
    void process(float* buffer, int numSamples, int channels);

private:
    double b0, b1, b2, a1, a2;
    std::vector<double> z1, z2; // For each channel
public:
    void prepare(int channels);
};

struct EqualizerBand {
    float frequency;
    float gainDb;
    float Q;
    BiquadFilter filter;
};

class EqualizerEngine {
public:
    EqualizerEngine();
    void init(int numBands, float sampleRate, int channels);
    void setBandGain(int index, float gainDb);
    void setBandFrequency(int index, float frequency);
    void setBandQ(int index, float Q);
    void setPreAmp(float gainDb);
    void process(float* buffer, int numSamples, int channels);

private:
    float mSampleRate;
    float mPreAmpLinear;
    std::mutex mBandMutex;
    std::vector<EqualizerBand> mBands;
    void updateBandFilter(int index);
};

#endif // EQUALIZER_ENGINE_H

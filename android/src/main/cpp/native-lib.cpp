#include <jni.h>
#include <android/log.h>
#include "EqualizerEngine.h"
#include <memory>

#define LOG_TAG "MyExoplayerNative"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)

static std::unique_ptr<EqualizerEngine> gEqualizer;

extern "C"
JNIEXPORT void JNICALL
Java_com_example_my_1exoplayer_MyExoplayerPlugin_sayHelloFromCpp(JNIEnv *env, jobject thiz) {
    LOGI("Hello from C++!");
}

// These are for the plugin interface to control the global equalizer instance
extern "C"
JNIEXPORT void JNICALL
Java_com_example_my_1exoplayer_MyExoplayerPlugin_nativeSetBandGain(JNIEnv *env, jobject thiz, jint index, jfloat gainDb) {
    if (gEqualizer) {
        gEqualizer->setBandGain(index, gainDb);
    }
}

extern "C"
JNIEXPORT void JNICALL
Java_com_example_my_1exoplayer_MyExoplayerPlugin_nativeSetPreAmp(JNIEnv *env, jobject thiz, jfloat gainDb) {
    if (gEqualizer) {
        gEqualizer->setPreAmp(gainDb);
    }
}

// These are called by CppEqualizerProcessor
extern "C"
JNIEXPORT void JNICALL
Java_com_example_my_1exoplayer_CppEqualizerProcessor_nativeInit(JNIEnv *env, jobject thiz, jint numBands, jfloat sampleRate, jint channels) {
    LOGI("Initializing CppEqualizerProcessor with %d bands at %.1f Hz, %d channels", numBands, sampleRate, channels);
    if (!gEqualizer) {
        gEqualizer = std::make_unique<EqualizerEngine>();
    }
    gEqualizer->init(numBands, sampleRate, channels);
}

extern "C"
JNIEXPORT void JNICALL
Java_com_example_my_1exoplayer_CppEqualizerProcessor_nativeProcess(JNIEnv *env, jobject thiz, jobject buffer, jint numSamples, jint channels) {
    if (gEqualizer) {
        float* data = (float*)env->GetDirectBufferAddress(buffer);
        if (data) {
            gEqualizer->process(data, numSamples, channels);
        }
    }
}

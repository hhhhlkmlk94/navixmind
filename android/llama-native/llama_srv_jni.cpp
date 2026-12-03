#include <jni.h>
#include <android/log.h>
#include <ggml-backend.h>
#include <llama.h>
#include <atomic>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#include <unistd.h>
#include <cstdlib>
#include <cstdio>
#include <algorithm>

int llama_server(int argc, char ** argv);
void llama_server_terminate();

namespace {
std::atomic<bool> running{false};
std::atomic<bool> stop_requested{false};
std::atomic<int> exit_code{0};
std::thread server_thread;
std::string active_backend;
std::once_flag backends_once;

std::string utf(JNIEnv * env, jstring value) {
    if (!value) return {};
    const char * chars = env->GetStringUTFChars(value, nullptr);
    if (!chars) return {};
    std::string result(chars);
    env->ReleaseStringUTFChars(value, chars);
    return result;
}

void prepareRuntime(const std::string & nativeDir, const std::string & dspDir) {
    if (!dspDir.empty()) {
        const char * existing = std::getenv("ADSP_LIBRARY_PATH");
        std::string path = dspDir + ";/vendor/lib/rfsa/adsp;/vendor/lib64/rfsa/adsp;/vendor/dsp/cdsp;/system/lib/rfsa/adsp;/system/vendor/lib/rfsa/adsp;/dsp";
        if (existing && *existing) path += ";" + std::string(existing);
        setenv("ADSP_LIBRARY_PATH", path.c_str(), 1);
        setenv("GGML_OPENCL_KERNEL_CACHE_DIR", (dspDir + "/../backend-cache").c_str(), 1);
    }
    setenv("GGML_HEXAGON_HOSTBUF", "0", 1);
    setenv("GGML_HEXAGON_OPPOLL", "0", 1);
    if (!nativeDir.empty()) chdir(nativeDir.c_str());
}

std::string devicesJson(const std::string & nativeDir, const std::string & dspDir) {
    prepareRuntime(nativeDir, dspDir);
    std::call_once(backends_once, [&nativeDir] {
        if (!nativeDir.empty()) ggml_backend_load_all_from_path(nativeDir.c_str());
        else ggml_backend_load_all();
    });
    llama_backend_init();
    std::string result = "[";
    for (size_t i = 0; i < ggml_backend_dev_count(); ++i) {
        auto * dev = ggml_backend_dev_get(i);
        if (!dev) continue;
        const char * name = ggml_backend_dev_name(dev);
        auto * reg = ggml_backend_dev_backend_reg(dev);
        const char * regName = reg ? ggml_backend_reg_name(reg) : "";
        std::string backend = "cpu";
        const std::string registration = regName ? regName : "";
        if (registration == "HTP") backend = "hexagon";
        else if (registration == "OpenCL") backend = "opencl";
        else if (registration == "Vulkan") backend = "vulkan";
        if (result.size() > 1) result += ",";
        result += "{\"name\":\"" + std::string(name ? name : "") + "\",\"backend\":\"" + backend + "\"}";
    }
    if (result == "[") {
        result += "{\"name\":\"CPU\",\"backend\":\"cpu\"}";
    }
    return result + "]";
}

}

extern "C" JNIEXPORT jstring JNICALL
Java_ai_navixmind_services_LlamaNativeBridge_nativeDevices(JNIEnv * env, jobject, jstring nativeDir, jstring dspDir) {
    const auto json = devicesJson(utf(env, nativeDir), utf(env, dspDir));
    return env->NewStringUTF(json.c_str());
}

extern "C" JNIEXPORT jboolean JNICALL
Java_ai_navixmind_services_LlamaNativeBridge_nativeStart(
    JNIEnv * env, jobject, jstring model, jstring device, jstring nativeDir,
    jstring dspDir, jint port, jint contextSize) {
    if (running.load() || server_thread.joinable()) return JNI_FALSE;
    const auto path = utf(env, model);
    const auto backend = utf(env, device);
    const auto nativeDirPath = utf(env, nativeDir);
    const auto dspDirPath = utf(env, dspDir);
    active_backend = backend;
    stop_requested.store(false);
    prepareRuntime(nativeDirPath, dspDirPath);
    llama_backend_init();
    std::vector<std::string> args = {"llama-server", "-m", path, "--host", "localhost",
        "--port", std::to_string(port), "--no-webui", "-c", std::to_string(contextSize),
        "--parallel", "1", "-ngl", backend.empty() || backend == "CPU" ? "0" : "99"};
    if (!backend.empty() && backend != "CPU") {
        args.insert(args.end(), {"--device", backend});
    }
    running.store(true);
    server_thread = std::thread([args]() mutable {
        std::vector<char *> argv;
        for (auto & arg : args) argv.push_back(arg.data());
        argv.push_back(nullptr);
        exit_code.store(llama_server(static_cast<int>(args.size()), argv.data()));
        running.store(false);
    });
    return JNI_TRUE;
}

extern "C" JNIEXPORT void JNICALL
Java_ai_navixmind_services_LlamaNativeBridge_nativeStop(JNIEnv *, jobject) {
    if (running.load() && !stop_requested.exchange(true)) llama_server_terminate();
    if (server_thread.joinable()) server_thread.join();
}

extern "C" JNIEXPORT jboolean JNICALL
Java_ai_navixmind_services_LlamaNativeBridge_nativeIsRunning(JNIEnv *, jobject) {
    return running.load() ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT jint JNICALL
Java_ai_navixmind_services_LlamaNativeBridge_nativeExitCode(JNIEnv *, jobject) {
    return exit_code.load();
}

extern "C" JNIEXPORT jstring JNICALL
Java_ai_navixmind_services_LlamaNativeBridge_nativeBackend(JNIEnv * env, jobject) {
    return env->NewStringUTF(active_backend.c_str());
}

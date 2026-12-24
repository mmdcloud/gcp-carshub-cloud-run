const emptyConfig = {
  BASE_URL: "",
  CDN_URL: "",
};

let configPromise = null;

/** Fetches and caches runtime URLs from `/api/config` once per browser session. */
export async function getRuntimeConfig() {
  if (typeof window === "undefined") {
    return emptyConfig;
  }
  if (window.__RUNTIME_CONFIG__) {
    return window.__RUNTIME_CONFIG__;
  }
  if (!configPromise) {
    configPromise = fetch("/api/config", { cache: "no-store" })
      .then((res) => (res.ok ? res.json() : emptyConfig))
      .then((data) => {
        window.__RUNTIME_CONFIG__ = {
          BASE_URL: data.BASE_URL || "",
          CDN_URL: data.CDN_URL || "",
        };
        return window.__RUNTIME_CONFIG__;
      })
      .catch(() => emptyConfig);
  }
  return configPromise;
}

/** Returns the runtime CDN hostname/IP resolved by `getRuntimeConfig`. */
export function getCdnUrl() {
  if (typeof window !== "undefined" && window.__RUNTIME_CONFIG__?.CDN_URL) {
    return window.__RUNTIME_CONFIG__.CDN_URL;
  }
  return "";
}

/** Attaches a request interceptor so an Axios instance uses the runtime `BASE_URL`. */
export function attachRuntimeBaseUrl(instance) {
  instance.interceptors.request.use(async (config) => {
    const runtimeConfig = await getRuntimeConfig();
    if (runtimeConfig.BASE_URL && !config.baseURL) {
      config.baseURL = runtimeConfig.BASE_URL;
    }
    return config;
  });
  return instance;
}

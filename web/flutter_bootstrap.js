(() => {
  const loading = window.jotcalcLoading;
  const sizes = /* release-download-sizes */ null;
  const rendererPath = 'canvaskit/canvaskit.wasm';
  const rendererUrl = new URL(rendererPath, document.baseURI).href;
  let measureDownloads = false;

  // Observe the loader's CanvasKit fetch while it streams to WebAssembly.
  async function fetch(url, options) {
    const response = await window.fetch(url, options);
    return measureDownloads && url === rendererUrl
      ? loading.trackResponse(rendererPath, response)
      : response;
  }

  {{flutter_js}}
  {{flutter_build_config}}

  const build = _flutter.buildConfig.builds[0];
  const config = {
    // The self-hosted release keeps the full runtime for all browsers.
    canvasKitVariant: _flutter.buildConfig.useLocalCanvasKit ? 'full' : 'auto',
  };

  function loadDownloadedScript(blob) {
    const url = URL.createObjectURL(new Blob([blob], { type: 'application/javascript' }));
    const script = document.createElement('script');
    function handleRuntimeError(event) {
      if (event.filename === url) loading.showLoadError();
    }
    window.addEventListener('error', handleRuntimeError);
    return new Promise((resolve, reject) => {
      script.addEventListener('load', resolve, { once: true });
      script.addEventListener('error', reject, { once: true });
      script.src = url;
      document.head.append(script);
    }).finally(() => {
      window.removeEventListener('error', handleRuntimeError);
      URL.revokeObjectURL(url);
      script.remove();
    });
  }

  function prepareMeasuredEntrypoint() {
    const path = build.mainJsPath;
    const url = new URL(path, document.baseURI).href;
    const nativeScript = document.createElement('script');
    try {
      nativeScript.src = url;
    } catch {
      // Sites enforcing Trusted Types can use Flutter's built-in script policy.
      return false;
    }

    loading.startTracking(sizes);
    const download = window.fetch(url).then(response => {
      if (!response.ok || response.headers.get('Content-Type')?.startsWith('text/html')) return null;
      return loading.trackResponse(path, response).blob();
    }).catch(() => null);

    // The shim lets Flutter start CanvasKit in parallel with the app download.
    build.mainJsPath = 'jotcalc_entrypoint.js';
    window.jotcalcLoadEntrypoint = async () => {
      delete window.jotcalcLoadEntrypoint;
      const blob = await download;
      if (blob) {
        try {
          await loadDownloadedScript(blob);
          return;
        } catch {
          // A site's script policy may require a regular same-origin script.
        }
      }
      loading.setPhase('正在加载应用…');
      loading.useStatusOnly();
      document.head.append(nativeScript);
    };
    return true;
  }

  if (loading && sizes && window.TransformStream && URL.createObjectURL) {
    measureDownloads = prepareMeasuredEntrypoint();
  }

  _flutter.loader.load({
    config,
    onEntrypointLoaded: async (engineInitializer) => {
      loading?.setPhase('正在初始化计算器…');
      const appRunner = await engineInitializer.initializeEngine(config);
      loading?.setPhase('正在绘制首屏…');
      await appRunner.runApp();
    },
  });
  if (measureDownloads) {
    window.flutterCanvasKitLoaded?.then(() => loading.rendererReady(rendererPath));
  }
})();

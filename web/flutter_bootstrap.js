{{flutter_js}}
{{flutter_build_config}}

// Same as Flutter's default start-up, plus: the loading screen in
// index.html fades out once the app is running.
_flutter.loader.load({
  onEntrypointLoaded: async function (engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine();
    await appRunner.runApp();
    const loading = document.getElementById("loading");
    if (loading) {
      loading.style.opacity = "0";
      setTimeout(() => loading.remove(), 300);
    }
  },
});

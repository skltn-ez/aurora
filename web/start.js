// Starts Aurora after flutter_bootstrap.js has defined _flutter.
// CanvasKit and any fallback font come from this same address, never a CDN.
var auroraConfig = {
  canvasKitBaseUrl: "canvaskit/",
  fontFallbackBaseUrl: "assets/fonts/",
};

_flutter.loader.load({
  config: auroraConfig,
  onEntrypointLoaded: async function (engineInitializer) {
    var appRunner = await engineInitializer.initializeEngine(auroraConfig);
    await appRunner.runApp();
    var opening = document.getElementById("aurora-opening");
    if (opening) opening.remove();
  },
});

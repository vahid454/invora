{{flutter_js}}
{{flutter_build_config}}

// Retire only Flutter's deprecated static-resource worker. Authentication,
// Firestore persistence and pending financial commands are never cleared here.
async function startInvora() {
  if ('serviceWorker' in navigator) {
    try {
      const registrations = await navigator.serviceWorker.getRegistrations();
      const legacy = registrations.filter((registration) =>
        [registration.active, registration.waiting, registration.installing]
          .some((worker) => worker && new URL(worker.scriptURL).pathname.endsWith('/flutter_service_worker.js')),
      );
      await Promise.all(legacy.map((registration) => registration.unregister()));
    } catch (_) {
      console.warn('Legacy application cache could not be retired; retry refresh if an old screen remains.');
    }
  }
  _flutter.loader.load();
}
startInvora();

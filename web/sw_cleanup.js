(async function () {
  try {
    if (!('serviceWorker' in navigator)) return;
    var hadController = !!navigator.serviceWorker.controller;
    var regs = await navigator.serviceWorker.getRegistrations();
    var unregistered = false;
    for (var i = 0; i < regs.length; i++) {
      if (await regs[i].unregister()) unregistered = true;
    }
    if ('caches' in window) {
      var keys = await caches.keys();
      for (var j = 0; j < keys.length; j++) {
        await caches.delete(keys[j]);
      }
    }
    if ((hadController || unregistered) && !sessionStorage.getItem('k743_sw_cleared')) {
      sessionStorage.setItem('k743_sw_cleared', '1');
      location.reload();
    }
  } catch (_) {
    // Ignore storage/service-worker access errors in restricted contexts.
  }
})();

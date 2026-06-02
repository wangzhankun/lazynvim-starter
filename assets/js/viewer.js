/* MKDP_IMG_VIEWER_PATCH_V2
 * 注入 viewer.js（CDN）实现图片无级缩放 / 拖拽 / 全屏。
 * viewer 委托在 .markdown-body 上，监听子树变化（debounce 后 destroy+rebuild），
 * 新出现的 <img> 才会被 Viewer 识别。
 */
(function() {
  var viewer = null, observer = null, timer = null;
  function rebuild() {
    if (!window.Viewer) return;
    var body = document.querySelector('.markdown-body');
    if (!body) return;
    if (!body.querySelector('img')) return;
    if (viewer) { try { viewer.destroy(); } catch (e) {} }
    viewer = new Viewer(body, {
      toolbar: {
        zoomIn: 1, zoomOut: 1, oneToOne: 1, reset: 1,
        prev: 1, next: 1, rotateLeft: 1, rotateRight: 1,
        flipHorizontal: 1, flipVertical: 1
      },
      navbar: false, title: false, tooltip: true, movable: true,
      zoomable: true, scalable: true, transition: false,
      zoomRatio: 0.2, minZoomRatio: 0.05, maxZoomRatio: 50,
      keyboard: true, backdrop: true,
      filter: function(img) { return !img.closest('.viewer-container'); }
    });
  }
  function schedule() { clearTimeout(timer); timer = setTimeout(rebuild, 150); }
  function attach() {
    var body = document.querySelector('.markdown-body');
    if (!body) { return setTimeout(attach, 200); }
    rebuild();
    if (observer) { observer.disconnect(); }
    observer = new MutationObserver(schedule);
    observer.observe(body, { childList: true, subtree: true });
  }
  function waitViewer(cb) {
    if (window.Viewer) return cb();
    var n = 0, t = setInterval(function() {
      if (window.Viewer || ++n > 50) { clearInterval(t); if (window.Viewer) cb(); }
    }, 100);
  }
  var run = function() { waitViewer(attach); };
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', run);
  } else {
    run();
  }
})();

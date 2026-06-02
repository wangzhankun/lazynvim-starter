/* MKDP_EXPORT_HTML_PATCH_V3
 * "下载完整 HTML"按钮脚本：
 *   - 把所有 <link rel="stylesheet"> fetch 回来内联到 <style>
 *   - 把 .markdown-body 内 <img> 全部转成 base64 data URI
 *   - 跨源 / CORS 失败的图片自动 fallback 到 /_plantuml_proxy<pathname>
 *   - 内联 viewer.js（CDN 拉一份内嵌 <script>）+ 注入离线初始化片段
 *   - 移除导出按钮 / viewer 弹层 DOM / mkdp 自身的 SPA <script>
 *   - 用 Blob + a[download] 触发浏览器保存
 */
(function() {
  function $(s, r) { return (r || document).querySelector(s); }
  function mkBtn() {
    if ($('.mkdp-export-btn')) return;
    var b = document.createElement('button');
    b.type = 'button';
    b.className = 'mkdp-export-btn';
    b.innerHTML = '\u2B07 \u4E0B\u8F7D HTML';
    b.addEventListener('click', exportHtml);
    document.body.appendChild(b);
  }
  function fetchText(url) {
    return fetch(url, { credentials: 'same-origin' }).then(function(r) {
      return r.ok ? r.text() : Promise.reject(new Error('GET ' + url + ' ' + r.status));
    });
  }
  function fetchDataUrl(url) {
    function toBlob(r) {
      if (!r.ok) throw new Error('GET ' + url + ' ' + r.status);
      return r.blob();
    }
    function toData(blob) {
      return new Promise(function(res, rej) {
        var fr = new FileReader();
        fr.onload = function() { res(fr.result); };
        fr.onerror = function() { rej(fr.error); };
        fr.readAsDataURL(blob);
      });
    }
    function viaProxy() {
      var u;
      try { u = new URL(url); } catch (e) { return Promise.reject(e); }
      var proxied = '/_plantuml_proxy' + u.pathname + (u.search || '');
      return fetch(proxied, { credentials: 'same-origin' }).then(toBlob).then(toData);
    }
    var sameOrigin = true;
    try { sameOrigin = (new URL(url).origin === location.origin); } catch (e) {}
    if (!sameOrigin) return viaProxy();
    return fetch(url, { credentials: 'same-origin' }).then(toBlob).then(toData)
      .catch(function() { return viaProxy(); });
  }
  function inlineCss(rawCss, baseUrl) {
    return rawCss.replace(/url\((['"]?)([^'")]+)\1\)/g, function(m, q, u) {
      if (/^(data:|https?:|\/\/)/i.test(u)) return m;
      try { return 'url(' + q + new URL(u, baseUrl).href + q + ')'; } catch (e) { return m; }
    });
  }
  function getTitle() {
    var h1 = $('.markdown-body h1');
    return (h1 && h1.textContent.trim()) || document.title || 'markdown';
  }
  function exportHtml() {
    var btn = $('.mkdp-export-btn');
    if (!btn) return;
    btn.disabled = true;
    btn.classList.remove('is-done', 'is-fail');
    btn.innerHTML = '\u23F3 \u6253\u5305\u4E2D\u2026';
    var doc = document.cloneNode(true);
    doc.querySelectorAll('.mkdp-export-btn,.viewer-container,.viewer-backdrop')
       .forEach(function(n) { n.remove(); });
    doc.querySelectorAll('script').forEach(function(n) { n.remove(); });
    doc.querySelectorAll('.mkdp-copy-btn').forEach(function(n) { n.remove(); });
    var head = doc.head, body = doc.body;
    var links = Array.prototype.slice.call(doc.querySelectorAll('link[rel="stylesheet"]'));
    var cssJobs = links.map(function(link) {
      var href = link.href;
      return fetchText(href).then(function(css) {
        var st = doc.createElement('style');
        st.setAttribute('data-from', link.getAttribute('href') || href);
        st.textContent = inlineCss(css, href);
        link.parentNode.replaceChild(st, link);
      }).catch(function() {});
    });
    var imgs = Array.prototype.slice.call(body.querySelectorAll('img'));
    var imgJobs = imgs.map(function(img) {
      var src = img.getAttribute('src') || '';
      if (!src || /^data:/i.test(src)) return Promise.resolve();
      var abs;
      try { abs = new URL(src, location.href).href; } catch (e) { return; }
      return fetchDataUrl(abs).then(function(d) {
        img.setAttribute('src', d);
        img.removeAttribute('srcset');
      }).catch(function() {});
    });
    var VIEWER_JS_URL = 'https://cdn.jsdelivr.net/npm/viewerjs@1.11.7/dist/viewer.min.js';
    var viewerJob = fetchText(VIEWER_JS_URL).then(function(js) {
      var s = doc.createElement('script');
      s.setAttribute('data-from', 'viewer.min.js');
      s.textContent = js;
      body.appendChild(s);
      var boot = doc.createElement('script');
      boot.setAttribute('data-from', 'mkdp-export-viewer-init');
      boot.textContent = [
        '(function(){',
        '  function boot(){',
        '    if(!window.Viewer) return;',
        '    var b=document.querySelector(".markdown-body");',
        '    if(!b||!b.querySelector("img")) return;',
        '    new Viewer(b,{',
        '      toolbar:{zoomIn:1,zoomOut:1,oneToOne:1,reset:1,prev:1,next:1,',
        '              rotateLeft:1,rotateRight:1,flipHorizontal:1,flipVertical:1},',
        '      navbar:false,title:false,tooltip:true,movable:true,',
        '      zoomable:true,scalable:true,transition:false,',
        '      zoomRatio:0.2,minZoomRatio:0.05,maxZoomRatio:50,',
        '      keyboard:true,backdrop:true,',
        '      filter:function(img){return !img.closest(".viewer-container");}',
        '    });',
        '  }',
        '  if(document.readyState==="loading"){',
        '    document.addEventListener("DOMContentLoaded",boot);',
        '  } else { boot(); }',
        '})();'
      ].join('\n');
      body.appendChild(boot);
    }).catch(function(e) { console.warn('[mkdp-export] viewer.js inline failed', e); });
    Promise.all(cssJobs.concat(imgJobs).concat([viewerJob])).then(function() {
      var title = doc.querySelector('title');
      if (!title) { title = doc.createElement('title'); head.insertBefore(title, head.firstChild); }
      title.textContent = getTitle();
      var html = '<!DOCTYPE html>\n' + doc.documentElement.outerHTML;
      var blob = new Blob([html], { type: 'text/html;charset=utf-8' });
      var url = URL.createObjectURL(blob);
      var a = document.createElement('a');
      a.href = url;
      a.download = getTitle().replace(/[\\/:*?"<>|]+/g, '_').slice(0, 80) + '.html';
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(function() { URL.revokeObjectURL(url); }, 2000);
      btn.classList.add('is-done');
      btn.innerHTML = '\u2705 \u5DF2\u5BFC\u51FA';
      setTimeout(reset, 1800);
    }).catch(function(e) {
      console.error('[mkdp-export]', e);
      btn.classList.add('is-fail');
      btn.innerHTML = '\u274C \u5BFC\u51FA\u5931\u8D25';
      setTimeout(reset, 2200);
    });
    function reset() {
      btn.disabled = false;
      btn.classList.remove('is-done', 'is-fail');
      btn.innerHTML = '\u2B07 \u4E0B\u8F7D HTML';
    }
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', mkBtn);
  } else {
    mkBtn();
  }
})();

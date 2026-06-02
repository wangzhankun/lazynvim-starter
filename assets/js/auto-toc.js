/* MKDP_AUTO_TOC_PATCH
 * 自动 TOC 脚本：mkdp 的 markdown-it-toc-done-right 需要文档里写 [[toc]] 才会生成
 * .table-of-contents 节点。这里改为前端自动生成：
 *   1) 监听 .markdown-body 子树变化
 *   2) 收集所有 h1~h6（markdown-it-anchor 已为标题生成 id）
 *   3) 按层级构建嵌套 <ul>，节点类名 .table-of-contents
 *      —— 与 mkdp_preview_options.toc.containerClass 及 mkdp.css 中的
 *         侧边栏样式选择器保持一致，零样式改动接管
 *   4) 文档中已有 .table-of-contents（用户写了 [[toc]]）则不覆盖
 */
(function() {
  var timer = null, observer = null, building = false;
  function slugify(s) {
    return (s || '').toLowerCase().trim()
      .replace(/[\s]+/g, '-')
      .replace(/[^\w\u4e00-\u9fa5\-]/g, '');
  }
  function build() {
    if (building) return;
    building = true;
    try {
      var body = document.querySelector('.markdown-body');
      if (!body) { return; }
      var heads = body.querySelectorAll('h1,h2,h3,h4,h5,h6');
      var old = body.querySelector('.table-of-contents.mkdp-auto-toc');
      if (old) old.remove();
      if (!heads.length) return;
      if (body.querySelector('.table-of-contents:not(.mkdp-auto-toc)')) return;
      var root = document.createElement('div');
      root.className = 'table-of-contents mkdp-auto-toc';
      var rootList = document.createElement('ul');
      root.appendChild(rootList);
      var stack = [{ level: 0, ul: rootList }];
      heads.forEach(function(h) {
        if (!h.id) {
          h.id = slugify(h.textContent) || ('h-' + Math.random().toString(36).slice(2, 8));
        }
        var lv = parseInt(h.tagName.substring(1), 10);
        while (stack.length > 1 && stack[stack.length - 1].level >= lv) { stack.pop(); }
        var parent = stack[stack.length - 1].ul;
        while (stack[stack.length - 1].level < lv - 1) {
          var filler = document.createElement('li');
          var sub = document.createElement('ul');
          filler.appendChild(sub);
          parent.appendChild(filler);
          stack.push({ level: stack[stack.length - 1].level + 1, ul: sub });
          parent = sub;
        }
        var li = document.createElement('li');
        var a = document.createElement('a');
        a.href = '#' + h.id;
        a.textContent = (h.textContent || '').replace(/^\s*¶\s*/, '').trim();
        li.appendChild(a);
        parent.appendChild(li);
        var sub2 = document.createElement('ul');
        li.appendChild(sub2);
        stack.push({ level: lv, ul: sub2 });
      });
      root.querySelectorAll('ul').forEach(function(u) {
        if (!u.children.length) u.remove();
      });
      body.insertBefore(root, body.firstChild);
    } finally {
      building = false;
    }
  }
  function schedule() { clearTimeout(timer); timer = setTimeout(build, 180); }
  function attach() {
    var body = document.querySelector('.markdown-body');
    if (!body) { return setTimeout(attach, 200); }
    build();
    if (observer) { observer.disconnect(); }
    observer = new MutationObserver(function(muts) {
      for (var i = 0; i < muts.length; i++) {
        var t = muts[i].target;
        if (t && t.closest && t.closest('.mkdp-auto-toc')) return;
      }
      schedule();
    });
    observer.observe(body, { childList: true, subtree: true });
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', attach);
  } else {
    attach();
  }
})();

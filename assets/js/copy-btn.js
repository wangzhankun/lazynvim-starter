/* MKDP_COPY_BTN_PATCH
 * 代码块复制按钮：用 MutationObserver 监听 .markdown-body 内容变化，
 * 给每个 <pre> 动态加 .mkdp-copy-btn；剪贴板优先 navigator.clipboard，
 * 失败回退到 document.execCommand('copy')。
 */
(function() {
  var LABEL = '复制', DONE = '已复制', FAIL = '失败';
  function copy(text, btn) {
    var ok = function() {
      btn.textContent = DONE;
      btn.classList.add('is-done');
      setTimeout(function() {
        btn.textContent = LABEL;
        btn.classList.remove('is-done');
      }, 1500);
    };
    var no = function() {
      btn.textContent = FAIL;
      btn.classList.add('is-fail');
      setTimeout(function() {
        btn.textContent = LABEL;
        btn.classList.remove('is-fail');
      }, 1500);
    };
    if (navigator.clipboard && window.isSecureContext) {
      navigator.clipboard.writeText(text).then(ok, fallback);
    } else {
      fallback();
    }
    function fallback() {
      try {
        var ta = document.createElement('textarea');
        ta.value = text;
        ta.style.position = 'fixed';
        ta.style.opacity = '0';
        document.body.appendChild(ta);
        ta.select();
        var r = document.execCommand('copy');
        document.body.removeChild(ta);
        r ? ok() : no();
      } catch (e) {
        no();
      }
    }
  }
  function decorate(pre) {
    if (pre.querySelector(':scope > .mkdp-copy-btn')) return;
    var btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'mkdp-copy-btn';
    btn.textContent = LABEL;
    btn.setAttribute('aria-label', '复制代码');
    btn.addEventListener('click', function(ev) {
      ev.preventDefault();
      var code = pre.querySelector('code');
      copy(code ? code.innerText : pre.innerText, btn);
    });
    pre.appendChild(btn);
  }
  function scan(root) {
    (root || document).querySelectorAll('.markdown-body pre').forEach(decorate);
  }
  var run = function() {
    scan();
    var body = document.querySelector('.markdown-body');
    if (!body) return;
    new MutationObserver(function() { scan(body); })
      .observe(body, { childList: true, subtree: true });
  };
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', run);
  } else {
    run();
  }
})();

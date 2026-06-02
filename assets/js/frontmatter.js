/* MKDP_FRONTMATTER_PATCH
 * 将 frontmatter（YAML 头部）转换为美观的表格。
 * 当 hide_yaml_meta=0 时，markdown-it 把 --- 渲染为 <hr>，
 * YAML 内容变成普通 <p>，这里检测第一个 <hr> 到第二个 <hr> 之间的内容并转换。
 */
(function() {
  function looksLikeYamlLine(text) {
    return /^[\w_-]+\s*:/.test(text.trim());
  }

  function parseYamlLines(lines) {
    var result = [];
    var currentKey = null, currentValue = '';
    for (var i = 0; i < lines.length; i++) {
      var trimmed = lines[i].trim();
      if (!trimmed) continue;
      var m = trimmed.match(/^([\w_-]+)\s*:\s*(.*)$/);
      if (m) {
        if (currentKey !== null) {
          result.push({ key: currentKey, value: currentValue.trim() });
        }
        currentKey = m[1];
        currentValue = m[2];
      } else {
        if (currentKey !== null) {
          currentValue += '\n' + lines[i];
        }
      }
    }
    if (currentKey !== null) {
      result.push({ key: currentKey, value: currentValue.trim() });
    }
    return result;
  }

  function buildTable(entries) {
    var table = document.createElement('table');
    table.className = 'mkdp-frontmatter-table';
    var tbody = document.createElement('tbody');
    for (var i = 0; i < entries.length; i++) {
      var row = document.createElement('tr');
      var th = document.createElement('th');
      th.textContent = entries[i].key;
      var td = document.createElement('td');
      td.textContent = entries[i].value;
      row.appendChild(th);
      row.appendChild(td);
      tbody.appendChild(row);
    }
    table.appendChild(tbody);
    return table;
  }

  function buildWrapper(entries) {
    var wrapper = document.createElement('div');
    wrapper.className = 'mkdp-frontmatter';

    var header = document.createElement('div');
    header.className = 'mkdp-frontmatter-header';
    header.textContent = '\u{1F4CB} Frontmatter';
    wrapper.appendChild(header);

    wrapper.appendChild(buildTable(entries));
    return wrapper;
  }

  function tryTransform(body) {
    if (!body || body.dataset.mkdpFrontmatterDone) return;

    var hrs = body.querySelectorAll(':scope > hr');
    if (hrs.length < 2) return;

    var firstHr = hrs[0];
    var secondHr = hrs[1];

    // 收集两个 <hr> 之间的所有元素
    var elements = [];
    var el = firstHr.nextElementSibling;
    while (el && el !== secondHr) {
      elements.push(el);
      el = el.nextElementSibling;
    }

    if (elements.length === 0) return;

    // 提取文本行
    var lines = [];
    for (var i = 0; i < elements.length; i++) {
      var text = (elements[i].textContent || '').trim();
      if (text) lines.push(text);
    }

    if (lines.length === 0) return;

    // 检查是否像 YAML（至少一半行匹配 key: value 格式）
    var yamlCount = 0;
    for (var j = 0; j < lines.length; j++) {
      if (looksLikeYamlLine(lines[j])) yamlCount++;
    }
    if (yamlCount === 0 || yamlCount < lines.length * 0.5) return;

    var entries = parseYamlLines(lines);
    if (entries.length === 0) return;

    var wrapper = buildWrapper(entries);

    // 移除两个 <hr> 和中间所有元素
    firstHr.remove();
    secondHr.remove();
    for (var k = 0; k < elements.length; k++) {
      elements[k].remove();
    }

    // 插入 wrapper 到 body 最前面
    body.insertBefore(wrapper, body.firstChild);
    body.dataset.mkdpFrontmatterDone = '1';
  }

  function run() {
    var body = document.querySelector('.markdown-body');
    if (!body) return;
    tryTransform(body);

    var observer = new MutationObserver(function() {
      tryTransform(body);
    });
    observer.observe(body, { childList: true, subtree: true });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', run);
  } else {
    run();
  }
})();

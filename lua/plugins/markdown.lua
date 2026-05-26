-- markdown-preview.nvim：远程 server 上的 LiveServer 预览模式
-- 1. server 启动 HTTP 服务并向外暴露（mkdp_open_to_the_world），本地浏览器直接访问
-- 2. 启动后将完整 URL 渲染到 markdown buffer 的 winbar，长驻显示
return {
  {
    "iamcco/markdown-preview.nvim",
    init = function()
      -- ------- LiveServer 模式 -------
      -- 监听所有网卡，让本机外（例如你本地的浏览器）可以访问 server 上的预览
      vim.g.mkdp_open_to_the_world = 1
      -- 留空表示绑定 0.0.0.0；如果 server 有公网/内网域名想强制使用，
      -- 可以改成具体 IP 或 hostname，例如 "10.0.0.5" 或 "my-dev-server"
      vim.g.mkdp_open_ip = ""
      -- 固定端口便于浏览器记忆与防火墙放通；端口被占会自动 +1
      vim.g.mkdp_port = "8765"
      -- 启动时在 :messages 中回显 URL（与 winbar 双保险）
      vim.g.mkdp_echo_preview_url = 1
      -- 关闭文件时不自动关闭预览，方便切换文件继续看
      vim.g.mkdp_auto_close = 0
      -- 打开 markdown buffer 时自动启动预览（无需手动 :MarkdownPreview）
      vim.g.mkdp_auto_start = 1
      -- 实时预览：0 = 编辑即刷新；1 = 仅在保存/光标移动时刷新
      vim.g.mkdp_refresh_slow = 0

      -- ------- 强制使用 light 主题（mkdp 内置 CSS 也会走 light 配色）-------
      vim.g.mkdp_theme = "light"

      -- ------- PlantUML 高清 + 内置 TOC -------
      -- uml.imageFormat='svg' 让 plantuml.com 返回矢量图，缩放/打印不模糊
      -- toc.containerClass 与下方 CSS 中的 .table-of-contents 选择器对齐
      -- 注意：Lua 空表 `{}` 经 nvim API 会被序列化成 JSON 数组 `[]`，
      -- 而 mkdp 在 server 端对这些字段做对象解构（...uml/...mkit 等），
      -- 把数组当对象解构会抛异常，导致 /page/<bufnr> 渲染崩溃 → 走到 404 兜底。
      -- 因此所有“空对象”必须用 vim.empty_dict() 显式声明。
      vim.g.mkdp_preview_options = {
        mkit = vim.empty_dict(),
        katex = vim.empty_dict(),
        uml = {
          imageFormat = "svg",
          -- 本地 PlantUML HTTP 服务（systemd user unit: plantuml.service）：
          --   java -jar /home/wangzhankun/opt/jar/plantuml-1.2026.2.jar --http-server:7324
          -- 注意：mkdp 的 plantuml 渲染由浏览器端发起，所以 server 字段必须是
          -- 你本地浏览器能访问到的地址（与访问 mkdp 8765 端口同样的 host）。
          -- 把下面的 host 替换为 server 的对外 IP/域名。如不想暴露端口，可用
          --   ssh -L 7324:127.0.0.1:7324 <server>
          -- 然后这里写 http://127.0.0.1:7324。
          -- mkdp 的 markdown-it-plantuml 会在 server 后追加 /<format>/<encoded>，
          -- PlantUML --http-server 直接接受 /svg/<encoded>，所以 URL 末尾不要加 /plantuml。
          server = "http://10.37.102.222:7324",
        },
        maid = vim.empty_dict(),
        disable_sync_scroll = 0,
        sync_scroll_type = "middle",
        hide_yaml_meta = 1,
        sequence_diagrams = vim.empty_dict(),
        flowchart_diagrams = vim.empty_dict(),
        content_editable = false,
        disable_filename = 0,
        toc = {
          listType = "ul",
          containerClass = "table-of-contents",
        },
      }

      -- 注入自定义 CSS：固定侧边栏 TOC + 图片悬停/点击放大
      vim.g.mkdp_markdown_css = vim.fn.stdpath("config") .. "/assets/mkdp.css"

      -- ------- Patch mkdp 前端 SPA 路由 bug -------
      -- mkdp 前端 startSocket 时会 history.replaceState 到 `/<bufnr>`，导致：
      --   1) 浏览器地址 /page/3 自动变 /3；
      --   2) 直接访问/刷新 /page/3 之外的写法均会 404。
      -- 这里同时给：
      --   a) routes.js 增加 `/<digits>` → index.html 的兜底路由；
      --   b) 前端 minified index.js 把 `replaceState(.../"<bufnr>")` 改成
      --      `replaceState(.../page/<bufnr>)`，从根上阻止 URL 被改写。
      local function patch_mkdp()
        local plugin_root = vim.fn.stdpath("data") .. "/lazy/markdown-preview.nvim"
        -- (a) routes.js: 加 /<digits> 兜底
        local routes = plugin_root .. "/app/routes.js"
        if vim.fn.filereadable(routes) == 1 then
          local lines = vim.fn.readfile(routes)
          local marker = "MKDP_BUFNR_ROUTE_PATCH"
          local already = false
          for _, l in ipairs(lines) do
            if l:find(marker, 1, true) then
              already = true
              break
            end
          end
          if not already then
            local patched, inserted = {}, false
            for _, l in ipairs(lines) do
              table.insert(patched, l)
              if (not inserted) and l:find("// /page/:number", 1, true) then
                table.insert(patched, "// " .. marker)
                table.insert(patched, "use((req, res, next) => {")
                table.insert(patched, "  if (/^\\/\\d+$/.test(req.asPath)) {")
                table.insert(patched, "    return fs.createReadStream('./out/index.html').pipe(res)")
                table.insert(patched, "  }")
                table.insert(patched, "  next()")
                table.insert(patched, "})")
                table.insert(patched, "")
                inserted = true
              end
            end
            if inserted then
              vim.fn.writefile(patched, routes)
              vim.notify("[mkdp] routes.js patched", vim.log.levels.INFO)
            end
          end
        end

        -- (b) 前端 index.js: 阻止 URL 被改写为 /<bufnr>
        local glob = plugin_root .. "/app/out/_next/static/*/pages/index.js"
        for _, idx in ipairs(vim.fn.glob(glob, false, true)) do
          local content = table.concat(vim.fn.readfile(idx, "b"), "\n")
          local needle = 'replaceState(null,"","/".concat(e))'
          local replacement = 'replaceState(null,"","/page/".concat(e))'
          if content:find(needle, 1, true) then
            content = content:gsub(vim.pesc(needle), replacement)
            vim.fn.writefile(vim.split(content, "\n", { plain = true }), idx, "b")
            vim.notify("[mkdp] index.js patched: keep /page/<bufnr> in URL", vim.log.levels.INFO)
          end
        end

        -- (c) index.html: 注入代码块复制按钮脚本（CSS 已在 mkdp.css 提供按钮样式）
        --     用 MutationObserver 监听 .markdown-body 内容变化，
        --     给每个 <pre> 动态加 .mkdp-copy-btn；剪贴板优先 navigator.clipboard，
        --     失败回退到 document.execCommand('copy')。
        local html = plugin_root .. "/app/out/index.html"
        local marker = "MKDP_COPY_BTN_PATCH"
        if vim.fn.filereadable(html) == 1 then
          local raw = table.concat(vim.fn.readfile(html, "b"), "\n")
          if not raw:find(marker, 1, true) then
            local snippet = table.concat({
              "<script>/* " .. marker .. " */(function(){",
              "  var LABEL='复制', DONE='已复制', FAIL='失败';",
              "  function copy(text, btn){",
              "    var ok=function(){btn.textContent=DONE;btn.classList.add('is-done');",
              "      setTimeout(function(){btn.textContent=LABEL;btn.classList.remove('is-done');},1500);};",
              "    var no=function(){btn.textContent=FAIL;btn.classList.add('is-fail');",
              "      setTimeout(function(){btn.textContent=LABEL;btn.classList.remove('is-fail');},1500);};",
              "    if(navigator.clipboard&&window.isSecureContext){",
              "      navigator.clipboard.writeText(text).then(ok,fallback);",
              "    } else { fallback(); }",
              "    function fallback(){try{",
              "      var ta=document.createElement('textarea');ta.value=text;",
              "      ta.style.position='fixed';ta.style.opacity='0';document.body.appendChild(ta);",
              "      ta.select();var r=document.execCommand('copy');document.body.removeChild(ta);",
              "      r?ok():no();}catch(e){no();}}",
              "  }",
              "  function decorate(pre){",
              "    if(pre.querySelector(':scope > .mkdp-copy-btn')) return;",
              "    var btn=document.createElement('button');",
              "    btn.type='button';btn.className='mkdp-copy-btn';btn.textContent=LABEL;",
              "    btn.setAttribute('aria-label','复制代码');",
              "    btn.addEventListener('click',function(ev){ev.preventDefault();",
              "      var code=pre.querySelector('code');copy(code?code.innerText:pre.innerText,btn);});",
              "    pre.appendChild(btn);",
              "  }",
              "  function scan(root){",
              "    (root||document).querySelectorAll('.markdown-body pre').forEach(decorate);",
              "  }",
              "  var run=function(){",
              "    scan();",
              "    var body=document.querySelector('.markdown-body');if(!body) return;",
              "    new MutationObserver(function(){scan(body);})",
              "      .observe(body,{childList:true,subtree:true});",
              "  };",
              "  if(document.readyState==='loading'){",
              "    document.addEventListener('DOMContentLoaded',run);",
              "  } else { run(); }",
              "})();</script>",
            }, "\n")
            local patched = raw:gsub("</body>", snippet .. "</body>", 1)
            vim.fn.writefile(vim.split(patched, "\n", { plain = true }), html, "b")
            vim.notify("[mkdp] index.html patched: copy button injected", vim.log.levels.INFO)
          end
        end

        -- (d) index.html: 注入 viewer.js（CDN）实现图片无级缩放 / 拖拽 / 全屏
        --     - viewer 委托在 .markdown-body 上
        --     - mkdp 通过 socket 把正文塞进 .markdown-body 内部，所以监听
        --       .markdown-body 子树变化（debounce 后 destroy+rebuild），
        --       新出现的 <img> 才会被 Viewer 识别。
        local marker_v = "MKDP_IMG_VIEWER_PATCH_V2"
        if vim.fn.filereadable(html) == 1 then
          local raw = table.concat(vim.fn.readfile(html, "b"), "\n")
          -- 升级：剥离旧版本（V1）注入，避免两份 viewer 抢 click 事件
          if raw:find("MKDP_IMG_VIEWER_PATCH", 1, true)
             and not raw:find(marker_v, 1, true) then
            raw = raw:gsub('<script src="https://cdn%.jsdelivr%.net/npm/viewerjs[^"]*"></script>%s*', "")
            raw = raw:gsub("<script>/%* MKDP_IMG_VIEWER_PATCH %*/.-</script>", "")
            vim.fn.writefile(vim.split(raw, "\n", { plain = true }), html, "b")
          end
          if not raw:find(marker_v, 1, true) then
            local snippet = table.concat({
              '<script src="https://cdn.jsdelivr.net/npm/viewerjs@1.11.7/dist/viewer.min.js"></script>',
              "<script>/* " .. marker_v .. " */(function(){",
              "  var viewer=null, observer=null, timer=null;",
              "  function rebuild(){",
              "    if(!window.Viewer) return;",
              "    var body=document.querySelector('.markdown-body');",
              "    if(!body) return;",
              "    if(!body.querySelector('img')) return;",
              "    if(viewer){try{viewer.destroy();}catch(e){}}",
              "    viewer=new Viewer(body,{",
              "      toolbar:{zoomIn:1,zoomOut:1,oneToOne:1,reset:1,prev:1,next:1,",
              "              rotateLeft:1,rotateRight:1,flipHorizontal:1,flipVertical:1},",
              "      navbar:false, title:false, tooltip:true, movable:true,",
              "      zoomable:true, scalable:true, transition:false,",
              "      zoomRatio:0.2, minZoomRatio:0.05, maxZoomRatio:50,",
              "      keyboard:true, backdrop:true,",
              "      filter:function(img){return !img.closest('.viewer-container');}",
              "    });",
              "  }",
              "  function schedule(){ clearTimeout(timer); timer=setTimeout(rebuild,150); }",
              "  function attach(){",
              "    var body=document.querySelector('.markdown-body');",
              "    if(!body){ return setTimeout(attach,200); }",
              "    rebuild();",
              "    if(observer){observer.disconnect();}",
              "    observer=new MutationObserver(schedule);",
              "    observer.observe(body,{childList:true, subtree:true});",
              "  }",
              "  function waitViewer(cb){",
              "    if(window.Viewer) return cb();",
              "    var n=0, t=setInterval(function(){",
              "      if(window.Viewer||++n>50){clearInterval(t); if(window.Viewer) cb();}",
              "    },100);",
              "  }",
              "  var run=function(){ waitViewer(attach); };",
              "  if(document.readyState==='loading'){",
              "    document.addEventListener('DOMContentLoaded',run);",
              "  } else { run(); }",
              "})();</script>",
            }, "\n")
            local patched = raw:gsub("</body>", snippet .. "</body>", 1)
            vim.fn.writefile(vim.split(patched, "\n", { plain = true }), html, "b")
            vim.notify("[mkdp] index.html patched: viewer.js (v2) injected", vim.log.levels.INFO)
          end
        end

        -- (f) routes.js: 注入 PlantUML 反代路由
        --     浏览器端 fetch 跨源 PlantUML 服务（10.37.102.222:7324）会被 CORS 拦截，
        --     无法把 SVG 转成 base64 内嵌进导出的 HTML。
        --     这里在 mkdp Express 后端开一条 /_plantuml_proxy/<rest> 路由，由后端
        --     直接 GET http://127.0.0.1:7324/<rest>（同机 loopback，无 CORS 概念），
        --     浏览器走同源请求即可拿到字节。
        --     上游硬编码 127.0.0.1:7324 —— PlantUML 与 mkdp 同机部署。
        do
          local routes_path = plugin_root .. "/app/routes.js"
          if vim.fn.filereadable(routes_path) == 1 then
            local lines = vim.fn.readfile(routes_path)
            local marker_p = "MKDP_PLANTUML_PROXY_PATCH"
            local already = false
            for _, l in ipairs(lines) do
              if l:find(marker_p, 1, true) then
                already = true
                break
              end
            end
            if not already then
              local snippet = {
                "// " .. marker_p,
                "use((req, res, next) => {",
                "  if (!/^\\/_plantuml_proxy(\\/|$)/.test(req.asPath)) return next()",
                "  const http = require('http')",
                "  const rest = req.asPath.replace(/^\\/_plantuml_proxy/, '') || '/'",
                "  const upstream = http.request({",
                "    host: '127.0.0.1', port: 7324, path: rest, method: 'GET',",
                "  }, ur => {",
                "    res.statusCode = ur.statusCode || 502",
                "    if (ur.headers['content-type']) res.setHeader('content-type', ur.headers['content-type'])",
                "    res.setHeader('access-control-allow-origin', '*')",
                "    ur.pipe(res)",
                "  })",
                "  upstream.on('error', err => {",
                "    res.statusCode = 502",
                "    res.end('plantuml proxy: ' + err.message)",
                "  })",
                "  upstream.end()",
                "})",
                "",
              }
              local patched, inserted = {}, false
              for _, l in ipairs(lines) do
                if (not inserted) and l:find("// /_next/path", 1, true) then
                  for _, s in ipairs(snippet) do
                    table.insert(patched, s)
                  end
                  inserted = true
                end
                table.insert(patched, l)
              end
              if inserted then
                vim.fn.writefile(patched, routes_path)
                vim.notify("[mkdp] routes.js patched: PlantUML proxy injected", vim.log.levels.INFO)
              end
            end
          end
        end

        -- (e) index.html: 注入“下载完整 HTML”按钮脚本
        --     - 把所有 <link rel="stylesheet"> fetch 回来内联到 <style>
        --     - 把 .markdown-body 内 <img> 全部转成 base64 data URI
        --     - 跨源 / CORS 失败的图片自动 fallback 到 /_plantuml_proxy<pathname>
        --     - 内联 viewer.js（CDN 拉一份内嵌 <script>）+ 注入离线初始化片段，
        --       让导出后的静态 HTML 仍可点击图片放大
        --     - 移除导出按钮 / viewer 弹层 DOM / mkdp 自身的 SPA <script>
        --     - 用 Blob + a[download] 触发浏览器保存
        local marker_e = "MKDP_EXPORT_HTML_PATCH_V3"
        if vim.fn.filereadable(html) == 1 then
          local raw = table.concat(vim.fn.readfile(html, "b"), "\n")
          -- 升级：剥离旧版本（V1 / V2）注入，避免按钮 / 逻辑叠加
          if (raw:find("MKDP_EXPORT_HTML_PATCH ", 1, true)
                or raw:find("MKDP_EXPORT_HTML_PATCH_V2", 1, true))
             and not raw:find(marker_e, 1, true) then
            raw = raw:gsub("<script>/%* MKDP_EXPORT_HTML_PATCH %*/.-</script>", "")
            raw = raw:gsub("<script>/%* MKDP_EXPORT_HTML_PATCH_V2 %*/.-</script>", "")
            vim.fn.writefile(vim.split(raw, "\n", { plain = true }), html, "b")
          end
          if not raw:find(marker_e, 1, true) then
            local snippet = table.concat({
              "<script>/* " .. marker_e .. " */(function(){",
              "  function $(s,r){return (r||document).querySelector(s);}",
              "  function mkBtn(){",
              "    if($('.mkdp-export-btn')) return;",
              "    var b=document.createElement('button');",
              "    b.type='button';b.className='mkdp-export-btn';",
              "    b.innerHTML='\\u2B07 \\u4E0B\\u8F7D HTML';", -- ⬇ 下载 HTML
              "    b.addEventListener('click',exportHtml);",
              "    document.body.appendChild(b);",
              "  }",
              "  function fetchText(url){",
              "    return fetch(url,{credentials:'same-origin'}).then(function(r){",
              "      return r.ok?r.text():Promise.reject(new Error('GET '+url+' '+r.status));",
              "    });",
              "  }",
              "  function fetchDataUrl(url){",
              "    function toBlob(r){",
              "      if(!r.ok) throw new Error('GET '+url+' '+r.status);",
              "      return r.blob();",
              "    }",
              "    function toData(blob){",
              "      return new Promise(function(res,rej){",
              "        var fr=new FileReader();",
              "        fr.onload=function(){res(fr.result);};",
              "        fr.onerror=function(){rej(fr.error);};",
              "        fr.readAsDataURL(blob);",
              "      });",
              "    }",
              "    /* 同源直接 fetch；跨源（典型场景：PlantUML server）走后端反代 */",
              "    function viaProxy(){",
              "      var u; try{u=new URL(url);}catch(e){return Promise.reject(e);}",
              "      var proxied='/_plantuml_proxy'+u.pathname+(u.search||'');",
              "      return fetch(proxied,{credentials:'same-origin'}).then(toBlob).then(toData);",
              "    }",
              "    var sameOrigin=true;",
              "    try{ sameOrigin=(new URL(url).origin===location.origin); }catch(e){}",
              "    if(!sameOrigin) return viaProxy();",
              "    return fetch(url,{credentials:'same-origin'}).then(toBlob).then(toData)",
              "      .catch(function(){ return viaProxy(); });",
              "  }",
              "  function inlineCss(rawCss, baseUrl){",
              "    /* 处理 @import 与 url(...) 的相对路径，转为 data: 之前先变绝对路径 */",
              "    return rawCss.replace(/url\\((['\"]?)([^'\")]+)\\1\\)/g,function(m,q,u){",
              "      if(/^(data:|https?:|\\/\\/)/i.test(u)) return m;",
              "      try{return 'url('+q+new URL(u,baseUrl).href+q+')';}catch(e){return m;}",
              "    });",
              "  }",
              "  function getTitle(){",
              "    var h1=$('.markdown-body h1');",
              "    return (h1&&h1.textContent.trim())||document.title||'markdown';",
              "  }",
              "  function exportHtml(){",
              "    var btn=$('.mkdp-export-btn');",
              "    if(!btn) return;",
              "    btn.disabled=true; btn.classList.remove('is-done','is-fail');",
              "    btn.innerHTML='\\u23F3 \\u6253\\u5305\\u4E2D\\u2026';", -- ⏳ 打包中…
              "    var doc=document.cloneNode(true);",
              "    /* 在克隆树里清理掉运行时元素 */",
              "    doc.querySelectorAll('.mkdp-export-btn,.viewer-container,.viewer-backdrop')",
              "       .forEach(function(n){n.remove();});",
              "    doc.querySelectorAll('script').forEach(function(n){n.remove();});",
              "    /* 复制按钮也无意义，导出后没有 JS 撑场 */",
              "    doc.querySelectorAll('.mkdp-copy-btn').forEach(function(n){n.remove();});",
              "    var head=doc.head, body=doc.body;",
              "    /* 1) 内联 CSS */",
              "    var links=Array.prototype.slice.call(doc.querySelectorAll('link[rel=\"stylesheet\"]'));",
              "    var cssJobs=links.map(function(link){",
              "      var href=link.href;",
              "      return fetchText(href).then(function(css){",
              "        var st=doc.createElement('style');",
              "        st.setAttribute('data-from',link.getAttribute('href')||href);",
              "        st.textContent=inlineCss(css,href);",
              "        link.parentNode.replaceChild(st,link);",
              "      }).catch(function(){/* 跳过失败的 link */});",
              "    });",
              "    /* 2) 把 .markdown-body 内的图片 + viewer 缩略图全部转 data URI */",
              "    var imgs=Array.prototype.slice.call(body.querySelectorAll('img'));",
              "    var imgJobs=imgs.map(function(img){",
              "      var src=img.getAttribute('src')||'';",
              "      if(!src||/^data:/i.test(src)) return Promise.resolve();",
              "      var abs; try{abs=new URL(src,location.href).href;}catch(e){return;}",
              "      return fetchDataUrl(abs).then(function(d){",
              "        img.setAttribute('src',d);",
              "        img.removeAttribute('srcset');",
              "      }).catch(function(){/* 单张失败不影响整体 */});",
              "    });",
              "    /* 3) 内联 viewer.js + 离线初始化脚本，让导出 HTML 仍能点图放大 */",
              "    var VIEWER_JS_URL='https://cdn.jsdelivr.net/npm/viewerjs@1.11.7/dist/viewer.min.js';",
              "    var viewerJob=fetchText(VIEWER_JS_URL).then(function(js){",
              "      var s=doc.createElement('script');",
              "      s.setAttribute('data-from','viewer.min.js');",
              "      s.textContent=js;",
              "      body.appendChild(s);",
              "      var boot=doc.createElement('script');",
              "      boot.setAttribute('data-from','mkdp-export-viewer-init');",
              "      boot.textContent=[",
              "        '(function(){',",
              "        '  function boot(){',",
              "        '    if(!window.Viewer) return;',",
              "        '    var b=document.querySelector(\".markdown-body\");',",
              "        '    if(!b||!b.querySelector(\"img\")) return;',",
              "        '    new Viewer(b,{',",
              "        '      toolbar:{zoomIn:1,zoomOut:1,oneToOne:1,reset:1,prev:1,next:1,',",
              "        '              rotateLeft:1,rotateRight:1,flipHorizontal:1,flipVertical:1},',",
              "        '      navbar:false,title:false,tooltip:true,movable:true,',",
              "        '      zoomable:true,scalable:true,transition:false,',",
              "        '      zoomRatio:0.2,minZoomRatio:0.05,maxZoomRatio:50,',",
              "        '      keyboard:true,backdrop:true,',",
              "        '      filter:function(img){return !img.closest(\".viewer-container\");}',",
              "        '    });',",
              "        '  }',",
              "        '  if(document.readyState===\"loading\"){',",
              "        '    document.addEventListener(\"DOMContentLoaded\",boot);',",
              "        '  } else { boot(); }',",
              "        '})();'",
              "      ].join('\\n');",
              "      body.appendChild(boot);",
              "    }).catch(function(e){console.warn('[mkdp-export] viewer.js inline failed',e);});",
              "    Promise.all(cssJobs.concat(imgJobs).concat([viewerJob])).then(function(){",
              "      /* 4) 给导出文件一个像样的标题 */",
              "      var title=doc.querySelector('title');",
              "      if(!title){title=doc.createElement('title');head.insertBefore(title,head.firstChild);}",
              "      title.textContent=getTitle();",
              "      /* 5) 序列化并触发下载 */",
              "      var html='<!DOCTYPE html>\\n'+doc.documentElement.outerHTML;",
              "      var blob=new Blob([html],{type:'text/html;charset=utf-8'});",
              "      var url=URL.createObjectURL(blob);",
              "      var a=document.createElement('a');",
              "      a.href=url;",
              "      a.download=getTitle().replace(/[\\\\/:*?\"<>|]+/g,'_').slice(0,80)+'.html';",
              "      document.body.appendChild(a); a.click(); a.remove();",
              "      setTimeout(function(){URL.revokeObjectURL(url);},2000);",
              "      btn.classList.add('is-done');",
              "      btn.innerHTML='\\u2705 \\u5DF2\\u5BFC\\u51FA';", -- ✅ 已导出
              "      setTimeout(reset,1800);",
              "    }).catch(function(e){",
              "      console.error('[mkdp-export]',e);",
              "      btn.classList.add('is-fail');",
              "      btn.innerHTML='\\u274C \\u5BFC\\u51FA\\u5931\\u8D25';", -- ❌ 导出失败
              "      setTimeout(reset,2200);",
              "    });",
              "    function reset(){",
              "      btn.disabled=false;",
              "      btn.classList.remove('is-done','is-fail');",
              "      btn.innerHTML='\\u2B07 \\u4E0B\\u8F7D HTML';",
              "    }",
              "  }",
              "  if(document.readyState==='loading'){",
              "    document.addEventListener('DOMContentLoaded',mkBtn);",
              "  } else { mkBtn(); }",
              "})();</script>",
            }, "\n")
            local patched = raw:gsub("</body>", snippet .. "</body>", 1)
            vim.fn.writefile(vim.split(patched, "\n", { plain = true }), html, "b")
            vim.notify("[mkdp] index.html patched: export-html injected", vim.log.levels.INFO)
          end
        end

        -- (g) index.html: 注入“自动 TOC”脚本
        --     mkdp 的 markdown-it-toc-done-right 需要文档里写 [[toc]] 才会生成
        --     .table-of-contents 节点。这里改为前端自动生成：
        --       1) 监听 .markdown-body 子树变化（与复制按钮、viewer 共用 debounce 思路）
        --       2) 收集所有 h1~h6（markdown-it-anchor 已为标题生成 id）
        --       3) 按层级构建嵌套 <ul>，节点类名 .table-of-contents
        --          —— 与 mkdp_preview_options.toc.containerClass 及 mkdp.css 中的
        --             侧边栏样式选择器保持一致，零样式改动接管
        --       4) 文档中已有 .table-of-contents（用户写了 [[toc]]）则不覆盖
        local marker_t = "MKDP_AUTO_TOC_PATCH"
        if vim.fn.filereadable(html) == 1 then
          local raw = table.concat(vim.fn.readfile(html, "b"), "\n")
          if not raw:find(marker_t, 1, true) then
            local snippet = table.concat({
              "<script>/* " .. marker_t .. " */(function(){",
              "  var timer=null, observer=null, building=false;",
              "  function slugify(s){",
              "    return (s||'').toLowerCase().trim()",
              "      .replace(/[\\s]+/g,'-')",
              "      .replace(/[^\\w\\u4e00-\\u9fa5\\-]/g,'');",
              "  }",
              "  function build(){",
              "    if(building) return; building=true;",
              "    try{",
              "      var body=document.querySelector('.markdown-body');",
              "      if(!body){return;}",
              "      var heads=body.querySelectorAll('h1,h2,h3,h4,h5,h6');",
              "      /* 移除旧的自动生成节点；用户手写的 [[toc]] 节点保留不动 */",
              "      var old=body.querySelector('.table-of-contents.mkdp-auto-toc');",
              "      if(old) old.remove();",
              "      if(!heads.length) return;",
              "      /* 已经有用户手写的 TOC，则跳过自动生成 */",
              "      if(body.querySelector('.table-of-contents:not(.mkdp-auto-toc)')) return;",
              "      var root=document.createElement('div');",
              "      root.className='table-of-contents mkdp-auto-toc';",
              "      var rootList=document.createElement('ul');",
              "      root.appendChild(rootList);",
              "      var stack=[{level:0,ul:rootList}];",
              "      heads.forEach(function(h){",
              "        if(!h.id){ h.id=slugify(h.textContent)||('h-'+Math.random().toString(36).slice(2,8)); }",
              "        var lv=parseInt(h.tagName.substring(1),10);",
              "        while(stack.length>1 && stack[stack.length-1].level>=lv){ stack.pop(); }",
              "        var parent=stack[stack.length-1].ul;",
              "        /* 若层级跳跃（例如 h2 直接到 h4），补一个空 li 持有子 ul */",
              "        while(stack[stack.length-1].level<lv-1){",
              "          var filler=document.createElement('li');",
              "          var sub=document.createElement('ul');",
              "          filler.appendChild(sub);",
              "          parent.appendChild(filler);",
              "          stack.push({level:stack[stack.length-1].level+1,ul:sub});",
              "          parent=sub;",
              "        }",
              "        var li=document.createElement('li');",
              "        var a=document.createElement('a');",
              "        a.href='#'+h.id;",
              "        a.textContent=(h.textContent||'').replace(/^\\s*¶\\s*/,'').trim();",
              "        li.appendChild(a);",
              "        parent.appendChild(li);",
              "        var sub2=document.createElement('ul');",
              "        li.appendChild(sub2);",
              "        stack.push({level:lv,ul:sub2});",
              "      });",
              "      /* 清理空 <ul>：避免空层级残留 */",
              "      root.querySelectorAll('ul').forEach(function(u){ if(!u.children.length) u.remove(); });",
              "      body.insertBefore(root, body.firstChild);",
              "    } finally { building=false; }",
              "  }",
              "  function schedule(){ clearTimeout(timer); timer=setTimeout(build,180); }",
              "  function attach(){",
              "    var body=document.querySelector('.markdown-body');",
              "    if(!body){ return setTimeout(attach,200); }",
              "    build();",
              "    if(observer){observer.disconnect();}",
              "    observer=new MutationObserver(function(muts){",
              "      /* 忽略我们自己造成的变更 */",
              "      for(var i=0;i<muts.length;i++){",
              "        var t=muts[i].target;",
              "        if(t && t.closest && t.closest('.mkdp-auto-toc')) return;",
              "      }",
              "      schedule();",
              "    });",
              "    observer.observe(body,{childList:true,subtree:true});",
              "  }",
              "  if(document.readyState==='loading'){",
              "    document.addEventListener('DOMContentLoaded',attach);",
              "  } else { attach(); }",
              "})();</script>",
            }, "\n")
            local patched = raw:gsub("</body>", snippet .. "</body>", 1)
            vim.fn.writefile(vim.split(patched, "\n", { plain = true }), html, "b")
            vim.notify("[mkdp] index.html patched: auto-toc injected", vim.log.levels.INFO)
          end
        end
      end
      pcall(patch_mkdp)

      -- ------- 自定义 “浏览器”：不在 server 上打开浏览器，只记录 URL -------
      -- markdown-preview.nvim 在启动后会调用 g:mkdp_browserfunc(url)
      vim.cmd([[
        function! _MkdpHandleUrl(url) abort
          let g:mkdp_preview_url = a:url
          " 给当前 buffer 所有可见窗口设置 winbar
          let l:bufnr = bufnr('%')
          for win in win_findbuf(l:bufnr)
            call setwinvar(win, '&winbar',
              \ '%#MarkdownPreviewUrl# 󰖟  Markdown Preview: ' . a:url . ' %*')
          endfor
          echohl MoreMsg
          echom '[markdown-preview] open in your local browser: ' . a:url
          echohl None
        endfunction
      ]])
      vim.g.mkdp_browserfunc = "_MkdpHandleUrl"

      -- ------- winbar 长驻：切换分屏/重新打开文件时仍显示 -------
      local group = vim.api.nvim_create_augroup("MkdpWinbar", { clear = true })
      vim.api.nvim_create_autocmd({ "BufWinEnter", "BufEnter", "WinEnter" }, {
        group = group,
        pattern = { "*.md", "*.markdown", "*.mdx" },
        callback = function()
          local url = vim.g.mkdp_preview_url
          if type(url) == "string" and url ~= "" then
            vim.wo.winbar = "%#MarkdownPreviewUrl# 󰖟  Markdown Preview: " .. url .. " %*"
          end
        end,
      })

      -- 调 :MarkdownPreviewStop 时清除 winbar 与缓存的 URL
      vim.api.nvim_create_autocmd("User", {
        group = group,
        pattern = "MarkdownPreviewStop", -- 由下面的命令包装触发
        callback = function()
          vim.g.mkdp_preview_url = ""
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            local buf = vim.api.nvim_win_get_buf(win)
            local ft = vim.api.nvim_get_option_value("filetype", { buf = buf })
            if ft == "markdown" or ft == "markdown.mdx" then
              vim.api.nvim_set_option_value("winbar", "", { win = win })
            end
          end
        end,
      })

      -- 包装 :MarkdownPreviewStop 让它在停止后触发 User 事件
      vim.api.nvim_create_autocmd("VimEnter", {
        group = group,
        once = true,
        callback = function()
          vim.api.nvim_create_user_command("MarkdownPreviewStopX", function()
            vim.cmd("MarkdownPreviewStop")
            vim.api.nvim_exec_autocmds("User", { pattern = "MarkdownPreviewStop" })
          end, {})
        end,
      })

      -- 配色（可被 colorscheme 覆盖）
      vim.api.nvim_set_hl(0, "MarkdownPreviewUrl", { fg = "#a6e3a1", bold = true })
    end,
  },
}

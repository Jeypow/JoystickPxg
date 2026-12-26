/* ============================================================================
 * JoystickPxg WebView2 Frontend Controller
 * Comunicação bidirecional em tempo real com AutoHotkey v2 (WebMainWindow.ahk)
 * ============================================================================ */

let appState = null;
let selectedType = "";   // "group" | "widget" | ""
let selectedId = "";
let activeGroupTab = 1;  // 1=Grupo, 2=Posição & Grid
let activeWidgetTab = 1; // 1=Exibição, 2=Ação, 3=Macro, 4=Temporizador, 5=Geral
let selectedStepIdx = 0; // 1-based index
let draggingWidgetId = "";

const SHAPE_OPTIONS = [
  ["circle", "Círculo"],
  ["square", "Quadrado"],
  ["rounded_square", "Quadrado Arredondado"],
  ["triangle", "Triângulo"],
  ["diamond", "Losango"],
  ["hexagon", "Hexágono"]
];

const CD_MODES = [
  ["always", "Sempre visível (mostra contagem)"],
  ["only_when_ready", "Exibir somente quando pronto (zerado)"],
  ["fade_in_during_cd", "Sumir ao acionar e voltar em fade carregando"]
];

const MOUSE_BTNS = [
  ["LButton", "Clique Esquerdo (LButton)"],
  ["RButton", "Clique Direito (RButton)"],
  ["MButton", "Clique do Meio (MButton)"],
  ["XButton1", "Mouse Voltar (XButton1)"],
  ["XButton2", "Mouse Avançar (XButton2)"],
  ["WheelUp", "Scroll Cima (WheelUp)"],
  ["WheelDown", "Scroll Baixo (WheelDown)"]
];

const COMMON_KEYS = [
  "", "Space", "Enter", "Escape", "Tab", "Backspace", "Delete",
  "Up", "Down", "Left", "Right",
  "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12",
  "1", "2", "3", "4", "5", "6", "7", "8", "9", "0",
  "w", "a", "s", "d", "q", "e", "r", "f", "z", "x", "c", "v",
  "LShift", "LCtrl", "LAlt", "Numpad0", "Numpad1", "Numpad2", "Numpad3"
];

let newStepKind = "tap";

function sendCmd(cmd, data = {}) {
  const payload = JSON.stringify({ cmd, ...data });
  try {
    if (window.chrome && window.chrome.webview) {
      window.chrome.webview.postMessage(payload);
    }
  } catch (err) {
    console.error("Bridge error:", err);
  }
}

if (window.chrome && window.chrome.webview) {
  window.chrome.webview.addEventListener("message", (evt) => {
    try {
      const msg = typeof evt.data === "string" ? JSON.parse(evt.data) : evt.data;
      if (!msg) return;
      if (msg.type === "state") {
        appState = msg.state;
        if (msg.selectType && msg.selectId) {
          selectedType = msg.selectType;
          selectedId = msg.selectId;
        }
        ensureValidSelection();
        renderAll();
      } else if (msg.type === "highlight") {
        const node = document.querySelector(`.tree-node[data-wid="${CSS.escape(msg.mappingId || "")}"]`);
        if (node) node.classList.toggle("pressed", !!msg.isDown);
      } else if (msg.type === "capturedStepKey") {
        if (msg.isMouse && msg.key) {
          newStepKind = "mouse";
          renderInspector();
          const sel = document.getElementById("ddlNewStepMouse");
          if (sel) sel.value = msg.key;
        } else {
          const inp = document.getElementById("edtNewStepKey");
          if (inp && msg.key) inp.value = msg.key;
        }
        const btn = document.getElementById("btnCapStepKey");
        if (btn) { btn.disabled = false; btn.textContent = "Capturar"; }
      } else if (msg.type === "captureDone") {
        const b1 = document.getElementById("btnCapKbdTrig");
        if (b1) { b1.disabled = false; b1.textContent = "Capturar"; }
        const b2 = document.getElementById("btnCapActKey");
        if (b2) { b2.disabled = false; b2.textContent = "Capturar"; }
        const b3 = document.getElementById("btnCapStepKey");
        if (b3) { b3.disabled = false; b3.textContent = "Capturar"; }
        const b4 = document.getElementById("btnCapGrpRadial");
        if (b4) { b4.disabled = false; b4.textContent = "Capturar"; }
      }
    } catch (e) {
      console.error("State parse error:", e);
    }
  });
}

// Bloqueia botões laterais do mouse (XButton1=3 / XButton2=4) de disparar Back/Forward no WebView2
["mousedown", "mouseup", "auxclick"].forEach((evName) => {
  window.addEventListener(evName, (e) => {
    if (e.button === 3 || e.button === 4) {
      e.preventDefault();
      e.stopPropagation();
    }
  }, true);
});

document.addEventListener("click", (e) => {
  if (!e.target.closest(".menu-wrap")) {
    closeAllMenus();
  }
  if (!e.target.closest("#ctxMenu") && !e.target.closest(".node-more-btn")) {
    closeContextMenu();
  }
});

document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") {
    closeAllMenus();
    closeContextMenu();
  }
});

function closeContextMenu() {
  const m = document.getElementById("ctxMenu");
  if (m) m.classList.add("hidden");
}

function ctxRun(cmd, data = {}) {
  closeContextMenu();
  sendCmd(cmd, data);
}

function openContextMenu(evt, type, id) {
  evt.preventDefault();
  evt.stopPropagation();
  closeAllMenus();

  selectNode(type, id);

  const menu = document.getElementById("ctxMenu");
  if (!menu || !appState) return;

  let html = "";
  if (type === "group") {
    const grp = (appState.groups || []).find(g => g.id === id);
    if (!grp) return;
    const hasCustomIcon = !!(grp.icon && grp.icon.trim());
    html = `
      <div class="ctx-header">Pasta: ${esc(grp.name)}</div>
      <button class="ctx-item primary-act" onclick="ctxRun('toggleGroupVisible',{groupId:'${esc(grp.id)}'})">
        <span>${grp.visible ? "Ocultar Grupo da Tela" : "Exibir Grupo na Tela"}</span>
      </button>
      <button class="ctx-item" onclick="ctxRun('soloGroup',{groupId:'${esc(grp.id)}'})">
        <span>Exibir Somente Este Grupo</span>
      </button>
      <button class="ctx-item primary-act" onclick="ctxRun('testGroupRadial',{groupId:'${esc(grp.id)}'})">
        <span>Abrir Roda OPie Agora</span>
      </button>
      <button class="ctx-item" onclick="ctxRun('setGroupHotkeys',{groupId:'${esc(grp.id)}', enabled:${grp.hotkeysEnabled ? 0 : 1}})">
        <span>${grp.hotkeysEnabled ? "Desativar Hotkeys do Grupo" : "Ativar Hotkeys do Grupo"}</span>
      </button>
      <button class="ctx-item" onclick="ctxRun('resetGroupCooldowns',{groupId:'${esc(grp.id)}'})">
        <span>Resetar Contadores (CD) do Grupo</span>
      </button>
      <div class="ctx-sep"></div>
      <button class="ctx-item" onclick="ctxRun('newWidgetInGroup',{groupId:'${esc(grp.id)}'})">
        <span>+ Novo Widget neste Grupo</span>
      </button>
      <button class="ctx-item" onclick="ctxRun('pickGroupIcon',{groupId:'${esc(grp.id)}'})">
        <span>Alterar Ícone do Grupo...</span>
      </button>
      ${hasCustomIcon ? `<button class="ctx-item" onclick="ctxRun('clearGroupIcon',{groupId:'${esc(grp.id)}'})"><span>Usar Ícone de Pasta Padrão</span></button>` : ""}
      <button class="ctx-item" onclick="ctxRun('promptRenameGroup',{groupId:'${esc(grp.id)}'})">
        <span>Renomear Grupo...</span>
      </button>
      <button class="ctx-item" onclick="ctxRun('exportWidgetGroup',{groupId:'${esc(grp.id)}'})">
        <span>Exportar Pacote de Widgets...</span>
      </button>
      <div class="ctx-sep"></div>
      <button class="ctx-item danger" onclick="ctxRun('deleteGroup',{groupId:'${esc(grp.id)}'})">
        <span>Excluir Grupo</span>
      </button>
    `;
  } else if (type === "widget") {
    const w = (appState.mappings || []).find(m => m.id === id);
    if (!w) return;
    const hasCustomIcon = !!(w.widgetIcon && w.widgetIcon.trim());
    const groups = appState.groups || [];
    html = `
      <div class="ctx-header">Widget: ${esc(w.name)}</div>
      <button class="ctx-item primary-act" onclick="ctxRun('toggleWidgetVisible',{mappingId:'${esc(w.id)}'})">
        <span>${w.isOpen ? "Ocultar Widget da Tela" : "Exibir Widget na Tela"}</span>
      </button>
      <button class="ctx-item" onclick="ctxRun('resetWidgetCooldown',{mappingId:'${esc(w.id)}'})">
        <span>Resetar Contador (Cooldown)</span>
      </button>
      <div class="ctx-sep"></div>
      <div class="ctx-section-lbl">Mover para Grupo</div>
      <div class="ctx-move-list">
        <button class="ctx-item" onclick="ctxRun('moveWidgetToGroup',{mappingId:'${esc(w.id)}', groupId:''})">
          <span>Sem Grupo</span>
          ${!w.groupId ? '<span class="ctx-check">✓</span>' : ""}
        </button>
        ${groups.map(g => `
          <button class="ctx-item" onclick="ctxRun('moveWidgetToGroup',{mappingId:'${esc(w.id)}', groupId:'${esc(g.id)}'})">
            <span>${esc(g.name)}</span>
            ${w.groupId === g.id ? '<span class="ctx-check">✓</span>' : ""}
          </button>
        `).join("")}
      </div>
      <div class="ctx-sep"></div>
      <button class="ctx-item" onclick="ctxRun('pickWidgetIcon',{mappingId:'${esc(w.id)}'})">
        <span>Alterar Ícone do Widget...</span>
      </button>
      ${hasCustomIcon ? `<button class="ctx-item" onclick="ctxRun('clearWidgetIcon',{mappingId:'${esc(w.id)}'})"><span>Usar Ícone de Círculo Padrão</span></button>` : ""}
      <button class="ctx-item" onclick="ctxRun('duplicateWidget',{mappingId:'${esc(w.id)}'})">
        <span>Duplicar Widget</span>
      </button>
      <div class="ctx-sep"></div>
      <button class="ctx-item danger" onclick="ctxRun('deleteWidget',{mappingId:'${esc(w.id)}'})">
        <span>Excluir Widget</span>
      </button>
    `;
  }

  menu.innerHTML = html;
  menu.classList.remove("hidden");

  const rect = menu.getBoundingClientRect();
  let x = evt.clientX;
  let y = evt.clientY;
  if (x + rect.width > window.innerWidth - 8) x = Math.max(8, window.innerWidth - rect.width - 8);
  if (y + rect.height > window.innerHeight - 8) y = Math.max(8, window.innerHeight - rect.height - 8);
  menu.style.left = x + "px";
  menu.style.top = y + "px";
}

function closeAllMenus() {
  document.querySelectorAll(".menu-wrap.open").forEach(el => el.classList.remove("open"));
}

function toggleMenu(name) {
  const target = document.querySelector(`.menu-wrap[data-menu="${name}"]`);
  const wasOpen = target && target.classList.contains("open");
  closeAllMenus();
  if (target && !wasOpen) target.classList.add("open");
}

function menuAction(cmd) {
  closeAllMenus();
  sendCmd(cmd);
}

function clearSearch() {
  const inp = document.getElementById("edtSearch");
  inp.value = "";
  renderSidebar();
}

function onOpacityInput(val) {
  document.getElementById("lblWinOpacity").textContent = val + "%";
}

function saveQuickSettings() {
  sendCmd("saveQuickSettings", {
    targetWindow: document.getElementById("edtTargetWin").value.trim(),
    sendMode: document.getElementById("ddlSendMode").value,
    deadzonePercent: Number(document.getElementById("edtDeadzone").value || 35)
  });
}

function ensureValidSelection() {
  if (!appState) return;
  if (selectedType === "group") {
    const ok = (appState.groups || []).some(g => g.id === selectedId);
    if (ok) return;
  }
  if (selectedType === "widget") {
    const ok = (appState.mappings || []).some(m => m.id === selectedId);
    if (ok) return;
  }
  if ((appState.groups || []).length > 0) {
    selectedType = "group";
    selectedId = appState.groups[0].id;
  } else if ((appState.mappings || []).length > 0) {
    selectedType = "widget";
    selectedId = appState.mappings[0].id;
  } else {
    selectedType = "";
    selectedId = "";
  }
}

function esc(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function applyTheme(theme) {
  const t = theme === "light" ? "light" : "dark";
  document.documentElement.setAttribute("data-theme", t);
  const icon = document.getElementById("themeIcon");
  const lbl = document.getElementById("themeLabel");
  if (icon && lbl) {
    if (t === "light") {
      icon.textContent = "☾";
      lbl.textContent = "Escuro";
    } else {
      icon.textContent = "☀";
      lbl.textContent = "Claro";
    }
  }
}

function toggleTheme() {
  const cur = document.documentElement.getAttribute("data-theme") === "light" ? "light" : "dark";
  const next = cur === "light" ? "dark" : "light";
  applyTheme(next);
  if (appState) appState.uiTheme = next;
  sendCmd("setUiTheme", { theme: next });
}

function renderAll() {
  if (!appState) return;
  applyTheme(appState.uiTheme || "dark");
  renderTopBars();
  renderSidebar();
  renderInspector();
}

function renderTopBars() {
  const s = appState;
  document.getElementById("lblVersion").textContent = "v" + (s.version || "1.1.1");
  document.getElementById("lblMenuVersion").textContent = "Versão atual: v" + (s.version || "1.1.1");
  document.getElementById("lblAutoUpdateCheck").textContent = s.checkUpdatesOnStartup ? "✓" : "";

  const dot = document.getElementById("statusDot");
  const stxt = document.getElementById("statusText");
  const btnPause = document.getElementById("btnToggleActive");
  const targetLbl = s.targetWindow ? s.targetWindow : "Global";
  if (s.isActive) {
    dot.classList.remove("paused");
    stxt.classList.remove("paused");
    stxt.textContent = "ATIVO — " + targetLbl;
    btnPause.textContent = "Pausar";
  } else {
    dot.classList.add("paused");
    stxt.classList.add("paused");
    stxt.textContent = "PAUSADO — " + targetLbl;
    btnPause.textContent = "Retomar";
  }

  const btnGrid = document.getElementById("btnGrid");
  btnGrid.textContent = s.gridEnabled ? "Grid: ON" : "Grid: OFF";
  btnGrid.classList.toggle("active-blue", !!s.gridEnabled);

  const btnLock = document.getElementById("btnLock");
  btnLock.textContent = s.locked ? "Travado" : "Destravado";
  btnLock.classList.toggle("active-gold", !!s.locked);

  const onlyOnTarget = s.onlyShowOnTargetWindow !== undefined ? !!s.onlyShowOnTargetWindow : true;
  const lblOnlyTarget = document.getElementById("lblOnlyOnTargetCheck");
  if (lblOnlyTarget) lblOnlyTarget.textContent = onlyOnTarget ? "✓" : "";
  const btnOnlyTarget = document.getElementById("btnOnlyOnTarget");
  if (btnOnlyTarget) {
    btnOnlyTarget.textContent = onlyOnTarget ? "Só no alvo ✓" : "Sempre visível";
    btnOnlyTarget.classList.toggle("active-blue", onlyOnTarget && !!(s.targetWindow && s.targetWindow.trim()));
  }

  // Profiles dropdown
  const ddl = document.getElementById("ddlProfile");
  ddl.innerHTML = (s.profiles || []).map(p =>
    `<option value="${esc(p)}" ${p === s.currentProfile ? "selected" : ""}>${esc(p)}</option>`
  ).join("");

  const edtT = document.getElementById("edtTargetWin");
  if (document.activeElement !== edtT) edtT.value = s.targetWindow || "";
  document.getElementById("ddlSendMode").value = s.sendMode === "Input" ? "Input" : "Event";
  const edtDz = document.getElementById("edtDeadzone");
  if (document.activeElement !== edtDz) edtDz.value = s.deadzonePercent ?? 35;

  const sldOp = document.getElementById("sldWinOpacity");
  sldOp.value = s.mainWindowOpacity ?? 88;
  document.getElementById("lblWinOpacity").textContent = (s.mainWindowOpacity ?? 88) + "%";

  document.getElementById("sbProfile").innerHTML =
    `Perfil: <strong>${esc(s.currentProfile)}</strong> (${(s.groups || []).length} grupos, ${(s.mappings || []).length} widgets)`;
  document.getElementById("sbDevices").innerHTML =
    `Dispositivos detectados: <strong style="color:${s.deviceCount > 0 ? 'var(--pxg-green)' : 'var(--pxg-muted)'}">${s.deviceCount || 0}</strong>`;
}

function renderSidebar() {
  if (!appState) return;
  const q = (document.getElementById("edtSearch").value || "").trim().toLowerCase();
  const container = document.getElementById("treeContainer");
  const mappingsById = new Map((appState.mappings || []).map(m => [m.id, m]));
  const groupedIds = new Set();

  let html = "";

  for (const grp of (appState.groups || [])) {
    const childWidgets = (grp.widgetIds || [])
      .map(id => mappingsById.get(id))
      .filter(Boolean);
    childWidgets.forEach(w => groupedIds.add(w.id));

    const grpMatches = !q || grp.name.toLowerCase().includes(q);
    const matchingChildren = childWidgets.filter(w =>
      !q || grpMatches || w.name.toLowerCase().includes(q) || (w.summary || "").toLowerCase().includes(q)
    );
    if (q && !grpMatches && matchingChildren.length === 0) continue;

    const isSel = selectedType === "group" && selectedId === grp.id;
    const expanded = q ? true : !!grp.expanded;

    const grpIconHtml = grp.iconUrl
      ? `<img class="node-icon-img" src="${esc(grp.iconUrl)}" alt="" />`
      : `<svg class="node-folder-svg ${grp.visible ? "vis" : ""}" viewBox="0 0 20 20" fill="currentColor"><path d="M2 5.5A1.5 1.5 0 0 1 3.5 4h4.17a1.5 1.5 0 0 1 1.06.44l1.06 1.06H16.5A1.5 1.5 0 0 1 18 7v7.5a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 2 14.5v-9z"/></svg>`;

    html += `<div class="tree-group">
      <div class="tree-node ${isSel ? "selected" : ""}"
           onclick="selectNode('group','${esc(grp.id)}')"
           ondblclick="sendCmd('toggleGroupVisible',{groupId:'${esc(grp.id)}'})"
           oncontextmenu="openContextMenu(event,'group','${esc(grp.id)}')"
           ondragover="onDropOver(event)"
           ondragleave="onDropLeave(event)"
           ondrop="onDropToGroup(event,'${esc(grp.id)}')">
        <div class="tree-node-left">
          <span class="tree-chevron" onclick="event.stopPropagation(); sendCmd('toggleGroupExpand',{groupId:'${esc(grp.id)}'})">${expanded ? "▾" : "▸"}</span>
          ${grpIconHtml}
          <div class="node-texts">
            <div class="node-name">${esc(grp.name)}</div>
          </div>
        </div>
        <div class="node-badges">
          ${(grp.radialEnabled || grp.radialTrigger) ? '<span class="badge-opie">OPie</span>' : ""}
          ${grp.hotkeysEnabled === 0 ? '<span class="badge-hk-off">HK OFF</span>' : ""}
          <span class="badge-count">(${childWidgets.length})</span>
          <button class="node-more-btn" title="Opções da pasta" onclick="openContextMenu(event,'group','${esc(grp.id)}')">⋮</button>
        </div>
      </div>`;

    if (expanded && matchingChildren.length > 0) {
      html += `<div class="tree-children">`;
      for (const w of matchingChildren) {
        html += renderWidgetNode(w);
      }
      html += `</div>`;
    }
    html += `</div>`;
  }

  // Sem Grupo
  const ungrouped = (appState.mappings || []).filter(m => !groupedIds.has(m.id));
  const filteredUngrouped = ungrouped.filter(w =>
    !q || w.name.toLowerCase().includes(q) || (w.summary || "").toLowerCase().includes(q)
  );

  html += `<div class="ungrouped-header"
                ondragover="onDropOver(event)"
                ondragleave="onDropLeave(event)"
                ondrop="onDropToGroup(event,'')">
    <span>Sem Grupo</span>
    <span>(${ungrouped.length})</span>
  </div>`;

  for (const w of filteredUngrouped) {
    html += renderWidgetNode(w);
  }

  container.innerHTML = html;
}

function renderWidgetNode(w) {
  const isSel = selectedType === "widget" && selectedId === w.id;
  const iconHtml = w.iconUrl
    ? `<img class="node-icon-img" src="${esc(w.iconUrl)}" alt="" />`
    : `<span class="node-dot ${w.isOpen ? "vis" : ""}"></span>`;
  return `<div class="tree-node ${isSel ? "selected" : ""}"
               data-wid="${esc(w.id)}"
               draggable="true"
               ondragstart="onDragStartWidget(event,'${esc(w.id)}')"
               onclick="selectNode('widget','${esc(w.id)}')"
               ondblclick="sendCmd('toggleWidgetVisible',{mappingId:'${esc(w.id)}'})"
               oncontextmenu="openContextMenu(event,'widget','${esc(w.id)}')">
    <div class="tree-node-left">
      ${iconHtml}
      <div class="node-texts">
        <div class="node-name">${esc(w.name)}</div>
        <div class="node-sub">${esc(w.summary || "")}</div>
      </div>
    </div>
    <button class="node-more-btn" title="Opções do widget" onclick="openContextMenu(event,'widget','${esc(w.id)}')">⋮</button>
  </div>`;
}

function onDragStartWidget(evt, wid) {
  draggingWidgetId = wid;
  evt.dataTransfer.setData("text/plain", wid);
}

function onDropOver(evt) {
  evt.preventDefault();
  evt.currentTarget.classList.add("drag-over");
}

function onDropLeave(evt) {
  evt.currentTarget.classList.remove("drag-over");
}

function onDropToGroup(evt, targetGroupId) {
  evt.preventDefault();
  evt.currentTarget.classList.remove("drag-over");
  const wid = draggingWidgetId || evt.dataTransfer.getData("text/plain");
  draggingWidgetId = "";
  if (wid) {
    sendCmd("moveWidgetToGroup", { mappingId: wid, groupId: targetGroupId });
  }
}

function selectNode(type, id) {
  selectedType = type;
  selectedId = id;
  selectedStepIdx = 0;
  renderSidebar();
  renderInspector();
}

function renderInspector() {
  const el = document.getElementById("inspectorContainer");
  if (!appState || !selectedType || !selectedId) {
    el.innerHTML = `<div class="insp-empty">
      <h3>Selecione um Grupo ou Widget</h3>
      <p>Clique em qualquer item na barra lateral à esquerda para editar sua aparência, ações, macros, temporizador ou posição no Grid.</p>
    </div>`;
    return;
  }

  if (selectedType === "group") {
    const grp = (appState.groups || []).find(g => g.id === selectedId);
    if (!grp) return;
    renderGroupInspector(el, grp);
  } else {
    const w = (appState.mappings || []).find(m => m.id === selectedId);
    if (!w) return;
    renderWidgetInspector(el, w);
  }
}

function renderGroupInspector(el, grp) {
  const count = (grp.widgetIds || []).length;
  el.innerHTML = `
    <div class="insp-header">
      <div>
        <h2 class="insp-title">${esc(grp.name)}</h2>
        <p class="insp-sub">${count} widget(s) neste grupo • Escala ${grp.scale}%</p>
      </div>
      <div class="btn-group">
        <button class="btn-primary" onclick="sendCmd('toggleGroupVisible',{groupId:'${esc(grp.id)}'})">
          ${grp.visible ? "Ocultar Grupo" : "Exibir Grupo na Tela"}
        </button>
        <button class="btn-secondary" onclick="sendCmd('soloGroup',{groupId:'${esc(grp.id)}'})">Só Este Grupo</button>
      </div>
    </div>

    <div class="tabs-bar">
      <button class="tab-btn ${activeGroupTab === 1 ? "active" : ""}" onclick="activeGroupTab=1; renderInspector()">Grupo</button>
      <button class="tab-btn ${activeGroupTab === 3 ? "active" : ""}" onclick="activeGroupTab=3; renderInspector()">Roda OPie</button>
      <button class="tab-btn ${activeGroupTab === 2 ? "active" : ""}" onclick="activeGroupTab=2; renderInspector()">Posição &amp; Grid</button>
    </div>

    ${activeGroupTab === 1 ? `
      <div class="panel-card">
        <div class="form-row">
          <span class="form-label">Nome do Grupo:</span>
          <input id="edtGrpName" class="pxg-input form-grow" value="${esc(grp.name)}" />
          <button class="btn-secondary btn-sm" onclick="sendCmd('renameGroup',{groupId:'${esc(grp.id)}', name:document.getElementById('edtGrpName').value})">Renomear</button>
        </div>
        <div class="form-row">
          <span class="form-label">Ícone na sidebar:</span>
          <input class="pxg-input form-grow" readonly value="${esc(grp.icon || "(Pasta padrão)")}" />
          <button class="btn-secondary btn-sm" onclick="sendCmd('pickGroupIcon',{groupId:'${esc(grp.id)}'})">Escolher...</button>
          <button class="btn-secondary btn-sm" onclick="sendCmd('clearGroupIcon',{groupId:'${esc(grp.id)}'})">Padrão</button>
        </div>
      </div>

      <div class="panel-card">
        <div class="toggle-row">
          <div>
            <div class="toggle-title">Exibir todos os widgets deste grupo na tela</div>
            <div class="toggle-desc">Reabre automaticamente ao iniciar ou trocar de perfil</div>
          </div>
          <div class="pxg-switch ${grp.visible ? "on" : ""}" onclick="sendCmd('setGroupVisible',{groupId:'${esc(grp.id)}', visible:${grp.visible ? 0 : 1}})"></div>
        </div>
        <div class="toggle-row">
          <div>
            <div class="toggle-title">Ativar hotkeys e gatilhos deste grupo</div>
            <div class="toggle-desc">Funciona de forma independente da visibilidade dos widgets na tela</div>
          </div>
          <div class="pxg-switch ${grp.hotkeysEnabled ? "on" : ""}" onclick="sendCmd('setGroupHotkeys',{groupId:'${esc(grp.id)}', enabled:${grp.hotkeysEnabled ? 0 : 1}})"></div>
        </div>
        <div class="toggle-row">
          <div>
            <div class="toggle-title">Arrastar widget move o grupo inteiro junto</div>
            <div class="toggle-desc">Segure Alt ao arrastar para mover apenas 1 widget individualmente</div>
          </div>
          <div class="pxg-switch ${grp.dragTogether ? "on" : ""}" onclick="sendCmd('setGroupDragTogether',{groupId:'${esc(grp.id)}', dragTogether:${grp.dragTogether ? 0 : 1}})"></div>
        </div>
      </div>

      <div class="panel-card">
        <div class="form-row" style="justify-content:space-between">
          <span class="toggle-title">Tamanho / Escala do Grupo</span>
          <span id="lblGrpScale" class="val-green">${grp.scale}%</span>
        </div>
        <input type="range" min="40" max="200" value="${grp.scale}" class="pxg-range" style="width:100%"
               oninput="document.getElementById('lblGrpScale').textContent=this.value+'%'"
               onchange="sendCmd('setGroupScale',{groupId:'${esc(grp.id)}', scale:Number(this.value)})" />
        <div class="form-row" style="justify-content:space-between; font-size:11px; color:var(--pxg-dim)">
          <span>40% (menor)</span><span>100% (base individual)</span><span>200% (dobro)</span>
        </div>
      </div>

      <div class="form-row" style="justify-content:space-between">
        <div class="btn-group">
          <button class="btn-primary" onclick="sendCmd('newWidgetInGroup',{groupId:'${esc(grp.id)}'})">+ Novo Widget neste Grupo</button>
          <button class="btn-secondary" onclick="sendCmd('exportWidgetGroup',{groupId:'${esc(grp.id)}'})">Exportar Pacote...</button>
          <button class="btn-secondary" onclick="sendCmd('importWidgetGroup')">Importar Pacote...</button>
        </div>
        <button class="btn-danger" onclick="sendCmd('deleteGroup',{groupId:'${esc(grp.id)}'})">Excluir Grupo</button>
      </div>
    ` : activeGroupTab === 3 ? renderGroupRadialTab(grp) : `
      <div class="panel-card">
        <div class="panel-card-title">Mover Grupo em Bloco</div>
        <div class="form-row" style="gap:24px">
          <div class="form-row">
            <span class="toggle-desc" style="font-size:12px">Passo (px):</span>
            <input id="edtNudgeStep" type="number" min="1" max="200" value="20" class="pxg-input" style="width:68px; text-align:center" />
          </div>
          <div class="nudge-pad">
            <div></div>
            <button class="btn-secondary" onclick="nudgeGroup('${esc(grp.id)}',0,-1)">↑</button>
            <div></div>
            <button class="btn-secondary" onclick="nudgeGroup('${esc(grp.id)}',-1,0)">←</button>
            <button class="btn-secondary" onclick="nudgeGroup('${esc(grp.id)}',0,1)">↓</button>
            <button class="btn-secondary" onclick="nudgeGroup('${esc(grp.id)}',1,0)">→</button>
          </div>
        </div>
        <div class="form-row" style="padding-top:8px; border-top:1px solid var(--pxg-border-soft)">
          <button class="btn-primary" onclick="sendCmd('alignGroupGrid',{groupId:'${esc(grp.id)}'})">Alinhar Grupo ao Grid Agora</button>
          <button class="btn-secondary" onclick="sendCmd('toggleGrid')">Ligar / Desligar Grid</button>
          <button class="btn-secondary" onclick="sendCmd('saveLayout')">Salvar Layout Atual...</button>
        </div>
      </div>
    `}
  `;
}

function renderGroupRadialTab(grp) {
  const rad = grp.radialRadius ?? 115;
  const itemSz = grp.radialItemSize ?? 52;
  const ancSz = grp.radialAnchorSize ?? 52;
  const rCol = (grp.radialColor || "38BDF8").toUpperCase();
  const rMode = grp.radialTriggerMode || "hold_release";
  const presets = [
    ["38BDF8", "Ciano OPie"],
    ["4280FB", "Azul PXG"],
    ["FACC15", "Dourado"],
    ["22C55E", "Verde"],
    ["A855F7", "Roxo"],
    ["EF4444", "Vermelho"]
  ];
  return `
    <div class="panel-card">
      <div class="toggle-row">
        <div>
          <div class="toggle-title">Exibir botão da Pasta na tela (abre a Roda OPie ao clicar)</div>
          <div class="toggle-desc">Um único botão flutuante arrastável que abre todos os widgets deste grupo em círculo ao redor</div>
        </div>
        <div class="pxg-switch ${grp.radialEnabled ? "on" : ""}" onclick="saveGroupRadial('${esc(grp.id)}',{radialEnabled:${grp.radialEnabled ? 0 : 1}})"></div>
      </div>

      <div class="form-row">
        <span class="form-label">Atalho da Roda:</span>
        <input id="edtGrpRadialTrig" class="pxg-input form-grow" value="${esc(grp.radialTrigger || "")}" placeholder="Ex: Alt+Q, Tab, XButton1, XButton2" />
        <button id="btnCapGrpRadial" class="btn-primary btn-sm" onclick="startGroupRadialCapture(this,'${esc(grp.id)}')">Capturar</button>
        <button class="btn-secondary btn-sm" onclick="sendCmd('setGroupRadialTrigger',{groupId:'${esc(grp.id)}', trigger:document.getElementById('edtGrpRadialTrig').value})">Aplicar</button>
        <button class="btn-danger btn-sm" onclick="sendCmd('setGroupRadialTrigger',{groupId:'${esc(grp.id)}', trigger:''})">Limpar</button>
      </div>

      <div class="form-row">
        <span class="form-label">Modo do Atalho:</span>
        <select id="ddlGrpRadialMode" class="pxg-select form-grow" onchange="saveGroupRadial('${esc(grp.id)}')">
          <option value="hold_release" ${rMode === "hold_release" ? "selected" : ""}>Segurar e Soltar — estilo OPie clássico (abre no mouse e aciona ao soltar)</option>
          <option value="toggle_click" ${rMode === "toggle_click" ? "selected" : ""}>Apertar para abrir e clicar no widget desejado</option>
        </select>
      </div>
    </div>

    <div class="panel-card">
      <div class="form-row">
        <span class="form-label">Raio da Roda:</span>
        <input id="sldGrpRad" type="range" min="65" max="240" value="${rad}" class="pxg-range form-grow"
               oninput="document.getElementById('lblGrpRad').textContent=this.value+'px'"
               onchange="saveGroupRadial('${esc(grp.id)}')" />
        <span id="lblGrpRad" class="val-blue" style="width:48px; text-align:right">${rad}px</span>
      </div>

      <div class="form-row">
        <span class="form-label">Ícones na Roda:</span>
        <input id="sldGrpRadItem" type="range" min="32" max="96" value="${itemSz}" class="pxg-range form-grow"
               oninput="document.getElementById('lblGrpRadItem').textContent=this.value+'px'"
               onchange="saveGroupRadial('${esc(grp.id)}')" />
        <span id="lblGrpRadItem" class="val-blue" style="width:48px; text-align:right">${itemSz}px</span>
      </div>

      <div class="form-row">
        <span class="form-label">Botão da Pasta:</span>
        <input id="sldGrpAncSz" type="range" min="32" max="100" value="${ancSz}" class="pxg-range form-grow"
               oninput="document.getElementById('lblGrpAncSz').textContent=this.value+'px'"
               onchange="saveGroupRadial('${esc(grp.id)}')" />
        <span id="lblGrpAncSz" class="val-green" style="width:48px; text-align:right">${ancSz}px</span>
      </div>

      <div class="form-row">
        <span class="form-label">Cor do Anel OPie:</span>
        <div class="opie-swatches">
          ${presets.map(([hex, title]) => `
            <button class="opie-swatch ${rCol === hex ? "active" : ""}" style="background:#${hex}" title="${title}"
                    onclick="saveGroupRadial('${esc(grp.id)}',{radialColor:'${hex}'})"></button>
          `).join("")}
        </div>
      </div>

      <div class="btn-group" style="padding-top:4px">
        <button class="btn-primary" onclick="sendCmd('testGroupRadial',{groupId:'${esc(grp.id)}'})">▶ Testar Roda OPie Agora</button>
      </div>
    </div>
  `;
}

function saveGroupRadial(groupId, overrides = {}) {
  sendCmd("saveGroupRadial", {
    groupId,
    radialTriggerMode: document.getElementById("ddlGrpRadialMode")?.value,
    radialRadius: Number(document.getElementById("sldGrpRad")?.value || 115),
    radialItemSize: Number(document.getElementById("sldGrpRadItem")?.value || 52),
    radialAnchorSize: Number(document.getElementById("sldGrpAncSz")?.value || 52),
    ...overrides
  });
}

function startGroupRadialCapture(btn, groupId) {
  if (btn) {
    btn.disabled = true;
    btn.textContent = "Aperte a tecla...";
  }
  sendCmd("captureGroupRadialTrigger", { groupId });
}

function nudgeGroup(groupId, dx, dy) {
  const step = Math.max(1, Number(document.getElementById("edtNudgeStep")?.value || 20));
  sendCmd("nudgeGroup", { groupId, dx: dx * step, dy: dy * step });
}

function renderWidgetInspector(el, w) {
  const act = w.action || {};
  const steps = act.steps || [];
  if (selectedStepIdx > steps.length) selectedStepIdx = steps.length;
  if (selectedStepIdx < 1 && steps.length > 0) selectedStepIdx = 1;

  el.innerHTML = `
    <div class="insp-header">
      <div>
        <h2 class="insp-title">${esc(w.name)}</h2>
        <p class="insp-sub">${esc(w.originText || "Widget Livre")} • ${esc(w.groupName || "Sem Grupo")}</p>
      </div>
      <button class="btn-primary" onclick="sendCmd('toggleWidgetVisible',{mappingId:'${esc(w.id)}'})">
        ${w.isOpen ? "Ocultar da Tela" : "Exibir na Tela"}
      </button>
    </div>

    <div class="tabs-bar">
      <button class="tab-btn ${activeWidgetTab === 1 ? "active" : ""}" onclick="activeWidgetTab=1; renderInspector()">Exibição</button>
      <button class="tab-btn ${activeWidgetTab === 2 ? "active" : ""}" onclick="activeWidgetTab=2; renderInspector()">Ação / Gatilho</button>
      <button class="tab-btn ${activeWidgetTab === 3 ? "active" : ""}" onclick="activeWidgetTab=3; renderInspector()">Macro / Passos</button>
      <button class="tab-btn ${activeWidgetTab === 4 ? "active" : ""}" onclick="activeWidgetTab=4; renderInspector()">Temporizador &amp; Fade</button>
      <button class="tab-btn ${activeWidgetTab === 5 ? "active" : ""}" onclick="activeWidgetTab=5; renderInspector()">Geral</button>
    </div>

    ${renderWidgetTabBody(w, act, steps)}
  `;
}

function renderWidgetTabBody(w, act, steps) {
  if (activeWidgetTab === 1) {
    const ww = act.widgetWidth || act.rotationCircleSize || 50;
    const wh = act.widgetHeight || act.rotationCircleSize || 50;
    const op = act.widgetOpacity ?? 50;
    const lockR = act.widgetLockRatio !== 0;
    return `
      <div class="panel-card">
        <div class="toggle-row">
          <div>
            <div class="toggle-title">Exibir como Widget flutuante na tela</div>
            <div class="toggle-desc">Mostra o botão transparente clicável sobre o jogo (sem roubar foco)</div>
          </div>
          <div class="pxg-switch ${act.syncRotation ? "on" : ""}" onclick="saveWidgetDisplay('${esc(w.id)}',{syncRotation:${act.syncRotation ? 0 : 1}})"></div>
        </div>

        <div class="grid-2">
          <div class="form-row">
            <span class="form-label" style="width:86px">Forma:</span>
            <select id="ddlWidShape" class="pxg-select form-grow" onchange="saveWidgetDisplay('${esc(w.id)}')">
              ${SHAPE_OPTIONS.map(([c, l]) => `<option value="${c}" ${(act.widgetShape || "circle") === c ? "selected" : ""}>${l}</option>`).join("")}
            </select>
          </div>
          <div class="form-row">
            <span class="form-label" style="width:86px">Orientação:</span>
            <select id="ddlWidOrient" class="pxg-select form-grow" onchange="saveWidgetDisplay('${esc(w.id)}')">
              <option value="vertical" ${(act.rotationOrientation || "vertical") === "vertical" ? "selected" : ""}>Vertical</option>
              <option value="horizontal" ${act.rotationOrientation === "horizontal" ? "selected" : ""}>Horizontal</option>
            </select>
          </div>
        </div>

        <div class="form-row">
          <span class="form-label" style="width:110px">Largura (px):</span>
          <input id="sldWidW" type="range" min="22" max="240" value="${ww}" class="pxg-range form-grow"
                 oninput="onDimSlide('w', this.value, ${lockR})" onchange="saveWidgetDisplay('${esc(w.id)}')" />
          <input id="edtWidW" type="number" min="22" max="240" value="${ww}" class="pxg-input" style="width:62px; text-align:center"
                 onchange="onDimSlide('w', this.value, ${lockR}); saveWidgetDisplay('${esc(w.id)}')" />
        </div>

        <div class="form-row">
          <span class="form-label" style="width:110px">Altura (px):</span>
          <input id="sldWidH" type="range" min="22" max="240" value="${wh}" class="pxg-range form-grow"
                 oninput="onDimSlide('h', this.value, ${lockR})" onchange="saveWidgetDisplay('${esc(w.id)}')" />
          <input id="edtWidH" type="number" min="22" max="240" value="${wh}" class="pxg-input" style="width:62px; text-align:center"
                 onchange="onDimSlide('h', this.value, ${lockR}); saveWidgetDisplay('${esc(w.id)}')" />
        </div>

        <div class="toggle-row">
          <span class="toggle-desc" style="font-size:12px">Manter proporção (W = H)</span>
          <div id="swLockRatio" class="pxg-switch ${lockR ? "on" : ""}" onclick="this.classList.toggle('on'); saveWidgetDisplay('${esc(w.id)}')"></div>
        </div>

        <div class="form-row">
          <span class="form-label" style="width:110px">Transparência:</span>
          <input id="sldWidOp" type="range" min="10" max="100" value="${op}" class="pxg-range form-grow"
                 oninput="document.getElementById('lblWidOp').textContent=this.value+'%'" onchange="saveWidgetDisplay('${esc(w.id)}')" />
          <span id="lblWidOp" class="val-green" style="width:44px; text-align:right">${op}%</span>
        </div>

        <div class="form-row">
          <span class="form-label" style="width:110px">Texto interno:</span>
          <input id="edtWidText" class="pxg-input form-grow" value="${esc(act.circleText || "")}" placeholder="(Automático)" onblur="saveWidgetDisplay('${esc(w.id)}')" />
          <button class="btn-primary btn-sm" onclick="sendCmd('openWidgetStyle',{mappingId:'${esc(w.id)}'})">Cores, Foto e Estilo...</button>
        </div>

        <div class="form-row">
          <span class="form-label" style="width:110px">Ícone na sidebar:</span>
          <input class="pxg-input form-grow" readonly value="${esc(w.widgetIcon || "(Círculo padrão)")}" />
          <button class="btn-secondary btn-sm" onclick="sendCmd('pickWidgetIcon',{mappingId:'${esc(w.id)}'})">Escolher...</button>
          <button class="btn-secondary btn-sm" onclick="sendCmd('clearWidgetIcon',{mappingId:'${esc(w.id)}'})">Padrão</button>
        </div>

        <div class="form-row" style="padding-top:6px; border-top:1px solid var(--pxg-border-soft)">
          <span class="form-label" style="width:110px">Posição na tela:</span>
          <span class="toggle-desc">X:</span>
          <input id="edtWidX" type="number" class="pxg-input" style="width:72px; text-align:center" value="${w.posX ?? 80}" />
          <span class="toggle-desc">Y:</span>
          <input id="edtWidY" type="number" class="pxg-input" style="width:72px; text-align:center" value="${w.posY ?? 80}" />
          <button class="btn-secondary btn-sm" onclick="sendCmd('moveWidgetPos',{mappingId:'${esc(w.id)}', x:Number(document.getElementById('edtWidX').value), y:Number(document.getElementById('edtWidY').value)})">Mover</button>
          <button class="btn-secondary btn-sm" onclick="sendCmd('alignWidgetGrid',{mappingId:'${esc(w.id)}'})">Alinhar ao Grid</button>
        </div>
      </div>
    `;
  }

  if (activeWidgetTab === 2) {
    const aType = act.type || "key";
    const mods = act.modifiers || [];
    return `
      <div class="panel-card">
        <div class="form-row">
          <span class="form-label">Sinal do Controle:</span>
          <input class="pxg-input form-grow" readonly value="${esc(w.originText || "Widget Livre (sem controle)")}" />
          <button class="btn-primary btn-sm" onclick="sendCmd('rebindControl',{mappingId:'${esc(w.id)}'})">Detectar Botão...</button>
          <button class="btn-secondary btn-sm" onclick="sendCmd('unbindControl',{mappingId:'${esc(w.id)}'})">Widget Livre</button>
        </div>
        <div class="form-row">
          <span class="form-label">Gatilho (Teclado/Mouse):</span>
          <input id="edtKbdTrig" class="pxg-input form-grow" value="${esc(w.keyboardTrigger || "")}" placeholder="Ex: G, F8, Alt+Q, XButton1, XButton2 (bloqueado na janela alvo)" />
          <button id="btnCapKbdTrig" class="btn-primary btn-sm" onclick="startCapture(this,'captureKeyboardTrigger','${esc(w.id)}')">Capturar</button>
          <button class="btn-secondary btn-sm" onclick="sendCmd('setKeyboardTrigger',{mappingId:'${esc(w.id)}', trigger:document.getElementById('edtKbdTrig').value})">Aplicar</button>
          <button class="btn-danger btn-sm" onclick="sendCmd('setKeyboardTrigger',{mappingId:'${esc(w.id)}', trigger:''})">Limpar</button>
        </div>
      </div>

      <div class="panel-card">
        <div class="form-row">
          <span class="form-label">Tipo de Ação:</span>
          <select id="ddlActType" class="pxg-select form-grow" onchange="saveWidgetAction('${esc(w.id)}')">
            <option value="key" ${aType === "key" ? "selected" : ""}>Tecla Simples</option>
            <option value="combo" ${aType === "combo" ? "selected" : ""}>Combinação (Ctrl / Shift / Alt / Win)</option>
            <option value="mouse" ${aType === "mouse" ? "selected" : ""}>Mouse</option>
            <option value="macro" ${aType === "macro" ? "selected" : ""}>Macro / Sequência</option>
          </select>
        </div>

        ${aType === "key" || aType === "combo" ? `
          <div class="form-row">
            <span class="form-label">Tecla:</span>
            <input id="edtActKey" class="pxg-input form-grow" value="${esc(act.key || "")}" placeholder="Ex: F1, Space, 1, Numpad1" onblur="saveWidgetAction('${esc(w.id)}')" />
            <button id="btnCapActKey" class="btn-primary btn-sm" onclick="startCapture(this,'captureActionKey','${esc(w.id)}')">Capturar</button>
            ${aType === "key" ? `
              <select class="pxg-select" style="width:128px" onchange="if(this.value){document.getElementById('edtActKey').value=this.value; saveWidgetAction('${esc(w.id)}');}">
                <option value="">Teclas comuns...</option>
                ${COMMON_KEYS.filter(Boolean).map(k => `<option value="${k}" ${act.key === k ? "selected" : ""}>${k}</option>`).join("")}
              </select>
            ` : ""}
          </div>
          ${aType === "combo" ? `
            <div class="form-row">
              <span class="form-label">Modificadores:</span>
              <div class="mod-checks">
                <label><input id="chkModCtrl" type="checkbox" ${mods.includes("Ctrl") ? "checked" : ""} onchange="saveWidgetAction('${esc(w.id)}')" /> Ctrl</label>
                <label><input id="chkModShift" type="checkbox" ${mods.includes("Shift") ? "checked" : ""} onchange="saveWidgetAction('${esc(w.id)}')" /> Shift</label>
                <label><input id="chkModAlt" type="checkbox" ${mods.includes("Alt") ? "checked" : ""} onchange="saveWidgetAction('${esc(w.id)}')" /> Alt</label>
                <label><input id="chkModWin" type="checkbox" ${mods.includes("Win") ? "checked" : ""} onchange="saveWidgetAction('${esc(w.id)}')" /> Win</label>
              </div>
            </div>
          ` : ""}
          <div class="form-row">
            <span class="form-label">Modo de disparo:</span>
            <select id="ddlActMode" class="pxg-select form-grow" onchange="saveWidgetAction('${esc(w.id)}')">
              <option value="hold" ${(act.triggerMode || "hold") === "hold" ? "selected" : ""}>Segurar enquanto pressionado (Hold)</option>
              <option value="tap" ${act.triggerMode === "tap" ? "selected" : ""}>Toque único (Tap)</option>
              <option value="toggle" ${act.triggerMode === "toggle" ? "selected" : ""}>Alternar (Toggle)</option>
              <option value="turbo" ${act.triggerMode === "turbo" ? "selected" : ""}>Turbo (repetir)</option>
            </select>
          </div>
          <div class="form-row">
            <span class="form-label">Intervalo Turbo (ms):</span>
            <input id="edtActTurbo" type="number" min="20" max="5000" class="pxg-input" style="width:90px" value="${act.turboMs ?? 120}" onchange="saveWidgetAction('${esc(w.id)}')" />
          </div>
        ` : aType === "mouse" ? `
          <div class="form-row">
            <span class="form-label">Botão do Mouse:</span>
            <select id="ddlMouseBtn" class="pxg-select form-grow" onchange="saveWidgetAction('${esc(w.id)}')">
              ${MOUSE_BTNS.map(([c, l]) => `<option value="${c}" ${(act.mouseButton || "LButton") === c ? "selected" : ""}>${l}</option>`).join("")}
            </select>
          </div>
          <div class="form-row">
            <span class="form-label">Modo de disparo:</span>
            <select id="ddlActMode" class="pxg-select form-grow" onchange="saveWidgetAction('${esc(w.id)}')">
              <option value="hold" ${(act.triggerMode || "hold") === "hold" ? "selected" : ""}>Segurar</option>
              <option value="tap" ${act.triggerMode === "tap" ? "selected" : ""}>Clique único</option>
              <option value="double" ${act.triggerMode === "double" ? "selected" : ""}>Duplo clique</option>
              <option value="turbo" ${act.triggerMode === "turbo" ? "selected" : ""}>Auto-Click (Turbo)</option>
            </select>
          </div>
        ` : `
          <div class="toggle-desc">Ação configurada como <strong>Macro / Sequência</strong>. Use a aba <strong>Macro / Passos</strong> ao lado para gerenciar os passos, estilos e trocas de botão.</div>
        `}
      </div>
    `;
  }

  if (activeWidgetTab === 3) {
    const mMode = (act.type === "macro") ? (act.triggerMode || "once") : "step_cycle";
    return `
      <div class="panel-card">
        <div class="form-row">
          <span class="form-label" style="width:118px">Modo da macro:</span>
          <select id="ddlMacroMode" class="pxg-select form-grow" onchange="sendCmd('setMacroMode',{mappingId:'${esc(w.id)}', mode:this.value})">
            <option value="once" ${mMode === "once" ? "selected" : ""}>Executar sequência 1 vez</option>
            <option value="repeat_hold" ${mMode === "repeat_hold" || mMode === "while_held" ? "selected" : ""}>Repetir enquanto segura</option>
            <option value="toggle_loop" ${mMode === "toggle_loop" ? "selected" : ""}>Alternar loop (liga/desliga)</option>
            <option value="step_cycle" ${mMode === "step_cycle" ? "selected" : ""}>Uma ação por clique (Ciclo / Rotação)</option>
          </select>
        </div>

        <div class="steps-table-wrap">
          <table class="steps-table">
            <thead>
              <tr><th style="width:36px">#</th><th>Ação</th><th>Tecla / Botão</th><th>Tempo / Info</th></tr>
            </thead>
            <tbody>
              ${steps.length === 0 ? `<tr><td colspan="4" style="text-align:center; color:var(--pxg-dim); padding:16px">Nenhum passo adicionado nesta macro.</td></tr>` :
                steps.map((st, idx) => `
                  <tr class="${selectedStepIdx === idx + 1 ? "selected" : ""}" onclick="selectedStepIdx=${idx + 1}; renderInspector()">
                    <td class="val-blue">${idx + 1}</td>
                    <td>${esc(st.kindLabel || st.type)}</td>
                    <td style="font-family:Consolas,monospace; color:var(--pxg-gold)">${esc(st.keyLabel || "-")}</td>
                    <td>${esc(st.info || "")}</td>
                  </tr>
                `).join("")}
            </tbody>
          </table>
        </div>

        <div class="btn-group">
          <button class="btn-secondary btn-sm" onclick="sendCmd('moveStep',{mappingId:'${esc(w.id)}', index:selectedStepIdx, dir:-1})">Subir</button>
          <button class="btn-secondary btn-sm" onclick="sendCmd('moveStep',{mappingId:'${esc(w.id)}', index:selectedStepIdx, dir:1})">Descer</button>
          <button class="btn-danger btn-sm" onclick="sendCmd('removeStep',{mappingId:'${esc(w.id)}', index:selectedStepIdx})">Remover</button>
          <button class="btn-danger btn-sm" onclick="sendCmd('clearSteps',{mappingId:'${esc(w.id)}'})">Limpar</button>
          <button class="btn-primary btn-sm" onclick="sendCmd('openStepStyle',{mappingId:'${esc(w.id)}', index:selectedStepIdx})">Estilo do Passo...</button>
          <button class="btn-secondary btn-sm" onclick="sendCmd('openStepOverrides',{mappingId:'${esc(w.id)}', index:selectedStepIdx})">Trocas de Botão...</button>
          <button class="btn-secondary btn-sm" onclick="sendCmd('bulkDelaySteps',{mappingId:'${esc(w.id)}'})">Trocar Todos ms...</button>
        </div>

        <div class="form-row" style="padding-top:8px; border-top:1px solid var(--pxg-border-soft)">
          <select id="ddlNewStepKind" class="pxg-select" onchange="newStepKind=this.value; renderInspector()">
            <option value="tap" ${newStepKind === "tap" ? "selected" : ""}>Clicar Tecla (Tap)</option>
            <option value="wait" ${newStepKind === "wait" ? "selected" : ""}>Aguardar Tempo (ms)</option>
            <option value="keydown" ${newStepKind === "keydown" ? "selected" : ""}>Segurar Tecla (Down)</option>
            <option value="keyup" ${newStepKind === "keyup" ? "selected" : ""}>Soltar Tecla (Up)</option>
            <option value="mouse" ${newStepKind === "mouse" ? "selected" : ""}>Clique de Mouse</option>
          </select>
          ${newStepKind === "mouse" ? `
            <select id="ddlNewStepMouse" class="pxg-select">
              ${MOUSE_BTNS.map(([c, l]) => `<option value="${c}">${l}</option>`).join("")}
            </select>
            <button id="btnCapStepKey" class="btn-secondary btn-sm" onclick="startCapture(this,'captureStepKey','${esc(w.id)}')">Capturar</button>
          ` : newStepKind !== "wait" ? `
            <input id="edtNewStepKey" class="pxg-input" style="width:104px" placeholder="Tecla (ex: F1)" />
            <button id="btnCapStepKey" class="btn-secondary btn-sm" onclick="startCapture(this,'captureStepKey','${esc(w.id)}')">Capturar</button>
            <div class="mod-checks">
              <label><input id="chkNewCtrl" type="checkbox" /> Ctrl</label>
              <label><input id="chkNewShift" type="checkbox" /> Shift</label>
              <label><input id="chkNewAlt" type="checkbox" /> Alt</label>
            </div>
          ` : ""}
          <span class="toggle-desc">${newStepKind === "wait" ? "Duração (ms):" : "Atraso (ms):"}</span>
          <input id="edtNewStepMs" type="number" min="0" max="60000" value="100" class="pxg-input" style="width:68px" />
          <button class="btn-primary btn-sm" onclick="addMacroStep('${esc(w.id)}')">+ Adicionar Passo</button>
        </div>
      </div>
    `;
  }

  if (activeWidgetTab === 4) {
    const cdSec = Number(act.cooldownSec || 0);
    const isMin = cdSec >= 60 && cdSec % 60 === 0;
    const cdVal = isMin ? cdSec / 60 : cdSec;
    return `
      <div class="panel-card">
        <div class="form-row">
          <span class="form-label">Cooldown do botão:</span>
          <input id="edtCdVal" type="number" min="0" max="3600" value="${cdVal}" class="pxg-input" style="width:86px; text-align:center" onchange="saveWidgetCooldown('${esc(w.id)}')" />
          <select id="ddlCdUnit" class="pxg-select" onchange="saveWidgetCooldown('${esc(w.id)}')">
            <option value="sec" ${!isMin ? "selected" : ""}>segundos</option>
            <option value="min" ${isMin ? "selected" : ""}>minutos</option>
          </select>
        </div>
        <div class="form-row">
          <span class="form-label">Modo de exibição:</span>
          <select id="ddlCdMode" class="pxg-select form-grow" onchange="saveWidgetCooldown('${esc(w.id)}')">
            ${CD_MODES.map(([c, l]) => `<option value="${c}" ${(act.cooldownDisplayMode || "always") === c ? "selected" : ""}>${l}</option>`).join("")}
          </select>
        </div>
        <div class="form-row">
          <span class="form-label">Duração do Fade (ms):</span>
          <input id="edtFadeMs" type="number" min="50" max="3000" value="${act.fadeDurationMs ?? 300}" class="pxg-input" style="width:90px; text-align:center" onchange="saveWidgetCooldown('${esc(w.id)}')" />
        </div>
        <div class="cd-desc-box">
          ${(act.cooldownDisplayMode || "always") === "only_when_ready"
            ? "O widget só aparece na tela quando o temporizador está zerado (pronto). Ao acionar, some imediatamente e volta em fade quando o tempo acaba."
            : (act.cooldownDisplayMode === "fade_in_during_cd"
              ? "Ao acionar, o widget some e vai reaparecendo gradualmente em fade enquanto o cooldown carrega, exibindo também a contagem regressiva de segundos."
              : "O widget permanece sempre visível na tela e mostra a contagem regressiva com arco/barra de recarga durante o cooldown.")}
        </div>
        <div class="btn-group" style="padding-top:4px">
          <button class="btn-primary" onclick="sendCmd('testCooldownFade',{mappingId:'${esc(w.id)}'})">▶ Testar Temporizador / Fade na Tela</button>
          <button class="btn-secondary" onclick="sendCmd('resetWidgetCooldown',{mappingId:'${esc(w.id)}'})">↺ Resetar Contador deste Widget</button>
          <button class="btn-secondary" onclick="sendCmd('resetAllCooldowns')">Resetar Todos os CDs</button>
        </div>
      </div>
    `;
  }

  // Tab 5: Geral
  return `
    <div class="panel-card">
      <div class="form-row">
        <span class="form-label">Nome do Widget:</span>
        <input id="edtGenName" class="pxg-input form-grow" value="${esc(w.name)}" />
        <button class="btn-secondary btn-sm" onclick="sendCmd('renameWidget',{mappingId:'${esc(w.id)}', name:document.getElementById('edtGenName').value})">Salvar Nome</button>
      </div>
      <div class="toggle-row">
        <div>
          <div class="toggle-title">Mapeamento ativado</div>
          <div class="toggle-desc">Desative temporariamente sem remover o widget</div>
        </div>
        <div class="pxg-switch ${w.enabled !== 0 ? "on" : ""}" onclick="sendCmd('setWidgetEnabled',{mappingId:'${esc(w.id)}', enabled:${w.enabled !== 0 ? 0 : 1}})"></div>
      </div>
      <div class="form-row">
        <span class="form-label">Grupo:</span>
        <select class="pxg-select form-grow" onchange="sendCmd('moveWidgetToGroup',{mappingId:'${esc(w.id)}', groupId:this.value})">
          <option value="" ${!w.groupId ? "selected" : ""}>(Sem Grupo)</option>
          ${(appState.groups || []).map(g => `<option value="${esc(g.id)}" ${w.groupId === g.id ? "selected" : ""}>${esc(g.name)}</option>`).join("")}
        </select>
      </div>
      <div class="form-row" style="padding-top:8px; border-top:1px solid var(--pxg-border-soft); justify-content:space-between">
        <button class="btn-secondary" onclick="sendCmd('duplicateWidget',{mappingId:'${esc(w.id)}'})">Duplicar Widget</button>
        <button class="btn-danger" onclick="sendCmd('deleteWidget',{mappingId:'${esc(w.id)}'})">Excluir Widget</button>
      </div>
    </div>
  `;
}

function onDimSlide(axis, val, lockR) {
  const num = Math.max(22, Math.min(240, Number(val || 50)));
  const locked = document.getElementById("swLockRatio")?.classList.contains("on") ?? lockR;
  const sldA = document.getElementById(axis === "w" ? "sldWidW" : "sldWidH");
  const edtA = document.getElementById(axis === "w" ? "edtWidW" : "edtWidH");
  if (sldA) sldA.value = num;
  if (edtA) edtA.value = num;
  if (locked) {
    const sldB = document.getElementById(axis === "w" ? "sldWidH" : "sldWidW");
    const edtB = document.getElementById(axis === "w" ? "edtWidH" : "edtWidW");
    if (sldB) sldB.value = num;
    if (edtB) edtB.value = num;
  }
}

function startCapture(btn, cmd, mappingId) {
  if (btn) {
    btn.disabled = true;
    btn.textContent = "Aperte a tecla...";
  }
  sendCmd(cmd, { mappingId });
}

function saveWidgetDisplay(mappingId, overrides = {}) {
  const payload = {
    mappingId,
    widgetShape: document.getElementById("ddlWidShape")?.value,
    rotationOrientation: document.getElementById("ddlWidOrient")?.value,
    widgetWidth: Number(document.getElementById("sldWidW")?.value || 50),
    widgetHeight: Number(document.getElementById("sldWidH")?.value || 50),
    widgetLockRatio: document.getElementById("swLockRatio")?.classList.contains("on") ? 1 : 0,
    widgetOpacity: Number(document.getElementById("sldWidOp")?.value || 50),
    circleText: document.getElementById("edtWidText")?.value ?? "",
    ...overrides
  };
  sendCmd("saveWidgetDisplay", payload);
}

function saveWidgetAction(mappingId) {
  const aType = document.getElementById("ddlActType")?.value || "key";
  const mods = [];
  if (document.getElementById("chkModCtrl")?.checked) mods.push("Ctrl");
  if (document.getElementById("chkModShift")?.checked) mods.push("Shift");
  if (document.getElementById("chkModAlt")?.checked) mods.push("Alt");
  if (document.getElementById("chkModWin")?.checked) mods.push("Win");
  sendCmd("saveWidgetAction", {
    mappingId,
    type: aType,
    key: document.getElementById("edtActKey")?.value || "",
    modifiers: mods,
    mouseButton: document.getElementById("ddlMouseBtn")?.value || "LButton",
    triggerMode: document.getElementById("ddlActMode")?.value || "hold",
    turboMs: Number(document.getElementById("edtActTurbo")?.value || 120)
  });
}

function addMacroStep(mappingId) {
  const kind = document.getElementById("ddlNewStepKind")?.value || newStepKind || "tap";
  const delayAfterMs = Number(document.getElementById("edtNewStepMs")?.value || 100);
  if (kind === "wait") {
    sendCmd("addMacroStep", { mappingId, kind: "wait", delayAfterMs });
    return;
  }
  if (kind === "mouse") {
    const mouseButton = document.getElementById("ddlNewStepMouse")?.value || "LButton";
    sendCmd("addMacroStep", { mappingId, kind: "mouse", mouseButton, delayAfterMs });
    return;
  }
  const key = (document.getElementById("edtNewStepKey")?.value || "").trim();
  if (!key) return;
  const mods = [];
  if (document.getElementById("chkNewCtrl")?.checked) mods.push("Ctrl");
  if (document.getElementById("chkNewShift")?.checked) mods.push("Shift");
  if (document.getElementById("chkNewAlt")?.checked) mods.push("Alt");
  sendCmd("addMacroStep", {
    mappingId,
    kind,
    key,
    modifiers: mods,
    delayAfterMs
  });
}

function saveWidgetCooldown(mappingId) {
  const val = Number(document.getElementById("edtCdVal")?.value || 0);
  const unit = document.getElementById("ddlCdUnit")?.value || "sec";
  sendCmd("saveWidgetCooldown", {
    mappingId,
    cooldownSec: unit === "min" ? val * 60 : val,
    cooldownDisplayMode: document.getElementById("ddlCdMode")?.value || "always",
    fadeDurationMs: Number(document.getElementById("edtFadeMs")?.value || 300)
  });
}

// Solicita estado inicial assim que o DOM carrega
window.addEventListener("DOMContentLoaded", () => {
  sendCmd("ready");
});

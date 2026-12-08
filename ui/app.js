// Mô phỏng chính xác 1-1 theo RTL Verilog: cache_memory.v, cache_controller.v, main_memory.v

const STATES = {
  IDLE: 0,
  LOOKUP: 1,
  HIT_RD: 2,
  HIT_WR: 3,
  MISS_RD: 4,
  MISS_WR: 5
};
const STATE_NAMES = ["IDLE", "LOOKUP", "HIT_RD", "HIT_WR", "MISS_RD", "MISS_WR"];

const hw = {
  clk: 0,
  hitCount: 0,
  missCount: 0,

  // Cache Memory (8 dòng x 14-bit)
  valid: new Array(8).fill(0),
  tag: new Array(8).fill(0),
  data: new Array(8).fill(0),

  // Main Memory (256 x 8-bit)
  mem: Array.from({ length: 256 }, (_, i) => i),
  memWritten: new Set(),
  mem_rdata: 0,
  mem_ready: 0,

  // Cache Controller FSM
  state: STATES.IDLE,
  addr_reg: 0,
  wdata_reg: 0,
  we_reg: 0,
  cpu_rdata: 0,

  // Tín hiệu CPU đầu vào
  cpu_req: 0,
  cpu_we: 0,
  cpu_addr: 0,
  cpu_wdata: 0
};

function getComb() {
  const index = hw.addr_reg & 0x07;
  const tagIn = (hw.addr_reg >> 3) & 0x1F;
  const cache_hit = hw.valid[index] === 1 && hw.tag[index] === tagIn ? 1 : 0;

  let cpu_ready = 0, cache_we = 0, cache_alloc = 0, mem_req = 0, mem_we = 0;
  switch (hw.state) {
    case STATES.IDLE:
    case STATES.HIT_RD:
      cpu_ready = 1;
      break;
    case STATES.HIT_WR:
      cache_we = 1;
      mem_req = 1;
      mem_we = 1;
      break;
    case STATES.MISS_RD:
      mem_req = 1;
      cache_we = hw.mem_ready;
      cache_alloc = hw.mem_ready;
      break;
    case STATES.MISS_WR:
      mem_req = 1;
      mem_we = 1;
      break;
  }

  let next_state = STATES.IDLE;
  switch (hw.state) {
    case STATES.IDLE:
      next_state = hw.cpu_req ? STATES.LOOKUP : STATES.IDLE;
      break;
    case STATES.LOOKUP:
      if (cache_hit) next_state = hw.we_reg ? STATES.HIT_WR : STATES.HIT_RD;
      else next_state = hw.we_reg ? STATES.MISS_WR : STATES.MISS_RD;
      break;
    case STATES.HIT_RD:
      next_state = STATES.IDLE;
      break;
    case STATES.HIT_WR:
      next_state = hw.mem_ready ? STATES.IDLE : STATES.HIT_WR;
      break;
    case STATES.MISS_RD:
      next_state = hw.mem_ready ? STATES.IDLE : STATES.MISS_RD;
      break;
    case STATES.MISS_WR:
      next_state = hw.mem_ready ? STATES.IDLE : STATES.MISS_WR;
      break;
  }

  return { index, tagIn, cache_hit, cpu_ready, cache_we, cache_alloc, mem_req, mem_we, next_state };
}

function stepClock() {
  const c = getComb();
  hw.clk += 1;

  // 1. Main Memory
  let next_mem_rdata = hw.mem_rdata;
  let next_mem_ready = 0;
  if (c.mem_req && !hw.mem_ready) {
    if (c.mem_we) {
      hw.mem[hw.addr_reg] = hw.wdata_reg;
      hw.memWritten.add(hw.addr_reg);
    } else {
      next_mem_rdata = hw.mem[hw.addr_reg];
    }
    next_mem_ready = 1;
  }

  // 2. Cache Memory
  if (c.cache_we) {
    const wdata = hw.state === STATES.MISS_RD ? hw.mem_rdata : hw.wdata_reg;
    hw.data[c.index] = wdata;
    if (c.cache_alloc) {
      hw.tag[c.index] = c.tagIn;
      hw.valid[c.index] = 1;
    }
  }

  // 3. Cache Controller
  const prevState = hw.state;
  if (prevState === STATES.IDLE && hw.cpu_req) {
    hw.addr_reg = hw.cpu_addr;
    hw.wdata_reg = hw.cpu_wdata;
    hw.we_reg = hw.cpu_we;
    hw.cpu_req = 0;
  }
  if (prevState === STATES.LOOKUP) {
    if (c.cache_hit) hw.hitCount += 1;
    else hw.missCount += 1;
    if (c.cache_hit && !hw.we_reg) {
      hw.cpu_rdata = hw.data[c.index];
    }
  } else if (prevState === STATES.MISS_RD && hw.mem_ready) {
    hw.cpu_rdata = hw.mem_rdata;
  }

  hw.mem_rdata = next_mem_rdata;
  hw.mem_ready = next_mem_ready;
  hw.state = c.next_state;

  addLog(prevState, hw.state, c);
  render();
}

function resetSystem() {
  hw.clk = 0;
  hw.hitCount = 0;
  hw.missCount = 0;
  hw.valid.fill(0);
  hw.tag.fill(0);
  hw.data.fill(0);
  hw.mem = Array.from({ length: 256 }, (_, i) => i);
  hw.memWritten.clear();
  hw.mem_rdata = 0;
  hw.mem_ready = 0;
  hw.state = STATES.IDLE;
  hw.addr_reg = 0;
  hw.wdata_reg = 0;
  hw.we_reg = 0;
  hw.cpu_rdata = 0;
  hw.cpu_req = 0;
  document.getElementById("logBox").innerHTML = '<div class="log-line">Reset: Valid[0..7] = 0</div>';
  render();
}

function hex2(v) {
  return v.toString(16).toUpperCase().padStart(2, "0");
}
function bin(v, w) {
  return v.toString(2).padStart(w, "0");
}

function addLog(fromS, toS, c) {
  const box = document.getElementById("logBox");
  let cls = "";
  let extra = "";
  if (fromS === STATES.LOOKUP) {
    cls = c.cache_hit ? "hit" : "miss";
    extra = c.cache_hit ? " [HIT]" : " [MISS]";
  }
  const op = hw.we_reg ? "WR" : "RD";
  const line = document.createElement("div");
  line.className = `log-line ${cls}`;
  line.textContent = `clk#${hw.clk} | ${STATE_NAMES[fromS]} → ${STATE_NAMES[toS]} | ${op} 0x${hex2(hw.addr_reg)}${extra}`;
  box.prepend(line);
}

function initMemGrid() {
  const memGrid = document.getElementById("memGrid");
  if (memGrid.children.length > 0) return;

  // Góc trống + Header cột 0..F
  const corner = document.createElement("div");
  corner.className = "mem-hdr";
  memGrid.appendChild(corner);

  for (let col = 0; col < 16; col++) {
    const h = document.createElement("div");
    h.className = "mem-hdr";
    h.textContent = col.toString(16).toUpperCase();
    memGrid.appendChild(h);
  }

  // 16 hàng: header hàng (00..F0) + 16 ô
  for (let row = 0; row < 16; row++) {
    const rh = document.createElement("div");
    rh.className = "mem-hdr";
    rh.textContent = hex2(row << 4);
    memGrid.appendChild(rh);

    for (let col = 0; col < 16; col++) {
      const addr = (row << 4) | col;
      const cell = document.createElement("div");
      cell.className = "mem-cell";
      cell.id = `mem-${addr}`;
      cell.title = `Addr 0x${hex2(addr)}`;
      memGrid.appendChild(cell);
    }
  }
}

function render() {
  const c = getComb();
  const total = hw.hitCount + hw.missCount;
  const rate = total > 0 ? Math.round((hw.hitCount / total) * 100) : 0;

  document.getElementById("clkCount").textContent = hw.clk;
  document.getElementById("hitCount").textContent = hw.hitCount;
  document.getElementById("missCount").textContent = hw.missCount;
  document.getElementById("hitRate").textContent = `${rate}%`;

  // Tách bit (khi IDLE preview theo ô Địa chỉ đang nhập; khi đang chạy hiển thị addr_reg đã chốt)
  const inputAddr = parseInt(document.getElementById("addrInput").value || "0", 16) & 0xFF;
  const viewAddr = hw.state === STATES.IDLE ? inputAddr : hw.addr_reg;
  const viewIdx = viewAddr & 0x07;
  const viewTag = (viewAddr >> 3) & 0x1F;
  const viewHit = hw.valid[viewIdx] === 1 && hw.tag[viewIdx] === viewTag ? 1 : 0;

  document.getElementById("addrFullHex").textContent = `0x${hex2(viewAddr)}`;
  document.getElementById("tagBits").textContent = bin(viewTag, 5);
  document.getElementById("tagHex").textContent = `0x${hex2(viewTag)}`;
  document.getElementById("indexBits").textContent = bin(viewIdx, 3);
  document.getElementById("indexDec").textContent = `Dòng ${viewIdx}`;

  document.getElementById("hitFormula").textContent =
    `Valid[${viewIdx}] && Tag[${viewIdx}] == ${bin(viewTag, 5)}`;
  const hitEl = document.getElementById("hitResult");
  hitEl.textContent = viewHit ? "HIT (1)" : "MISS (0)";
  hitEl.className = `pill ${viewHit ? "hit" : "miss"}`;

  // FSM tô màu theo nhóm trạng thái
  document.querySelectorAll(".fsm-node").forEach((n) => {
    const s = Number(n.dataset.state);
    n.classList.remove("active-idle", "active-lookup", "active-hit", "active-miss");
    if (s === hw.state) {
      if (s === STATES.IDLE) n.classList.add("active-idle");
      else if (s === STATES.LOOKUP) n.classList.add("active-lookup");
      else if (s === STATES.HIT_RD || s === STATES.HIT_WR) n.classList.add("active-hit");
      else n.classList.add("active-miss");
    }
  });

  // Tín hiệu dây
  const sigs = [
    ["cpu_ready", c.cpu_ready, false],
    ["cpu_rdata", `0x${hex2(hw.cpu_rdata)}`, true],
    ["cache_hit", c.cache_hit, false],
    ["cache_we", c.cache_we, false],
    ["cache_alloc", c.cache_alloc, false],
    ["mem_req", c.mem_req, false],
    ["mem_we", c.mem_we, false],
    ["mem_ready", hw.mem_ready, false]
  ];
  document.getElementById("signalsGrid").innerHTML = sigs
    .map(([k, v, isHex]) => {
      const cls = isHex ? "hex" : v === 1 ? "on" : "";
      return `<div class="sig"><span>${k}</span><strong class="${cls}">${v}</strong></div>`;
    })
    .join("");

  // Cache table
  const tbody = document.getElementById("cacheBody");
  tbody.innerHTML = "";
  for (let i = 0; i < 8; i++) {
    const tr = document.createElement("tr");
    if (hw.state !== STATES.IDLE && i === c.index) {
      if (hw.state === STATES.LOOKUP) tr.className = "row-lookup";
      else if (hw.state === STATES.HIT_RD || hw.state === STATES.HIT_WR) tr.className = "row-hit";
      else tr.className = "row-miss";
    }
    const ramAddr = hw.valid[i] ? `0x${hex2((hw.tag[i] << 3) | i)}` : "—";
    tr.innerHTML = `
      <td>${i} <span class="ram-tag">(${bin(i, 3)})</span></td>
      <td><span class="v-badge ${hw.valid[i] ? "v1" : "v0"}">${hw.valid[i]}</span></td>
      <td>${bin(hw.tag[i], 5)}</td>
      <td class="data-val">0x${hex2(hw.data[i])}</td>
      <td class="ram-tag">${ramAddr}</td>
    `;
    tbody.appendChild(tr);
  }

  // Main Memory 256 ô
  initMemGrid();
  for (let i = 0; i < 256; i++) {
    const cell = document.getElementById(`mem-${i}`);
    cell.textContent = hex2(hw.mem[i]);
    cell.classList.toggle("active", c.mem_req === 1 && i === hw.addr_reg);
    cell.classList.toggle("written", hw.memWritten.has(i));
  }
}

function sendCommand(autoRun = false) {
  const op = Number(document.getElementById("opSelect").value);
  const addr = parseInt(document.getElementById("addrInput").value || "0", 16) & 0xFF;
  const wdata = parseInt(document.getElementById("wdataInput").value || "0", 16) & 0xFF;

  if (hw.state !== STATES.IDLE) {
    while (hw.state !== STATES.IDLE) stepClock();
  }
  hw.cpu_req = 1;
  hw.cpu_we = op;
  hw.cpu_addr = addr;
  hw.cpu_wdata = wdata;
  stepClock();

  if (autoRun) {
    let guard = 0;
    while (hw.state !== STATES.IDLE && guard++ < 10) stepClock();
  }
}

document.getElementById("opSelect").addEventListener("change", (e) => {
  document.getElementById("wdataField").style.opacity = e.target.value === "1" ? "1" : "0.4";
});
document.getElementById("addrInput").addEventListener("input", () => {
  if (hw.state === STATES.IDLE) render();
});
document.getElementById("sendBtn").addEventListener("click", () => sendCommand(false));
document.getElementById("stepBtn").addEventListener("click", stepClock);
document.getElementById("runBtn").addEventListener("click", () => {
  if (hw.state === STATES.IDLE && !hw.cpu_req) sendCommand(true);
  else {
    let guard = 0;
    while (hw.state !== STATES.IDLE && guard++ < 10) stepClock();
  }
});
document.getElementById("resetBtn").addEventListener("click", resetSystem);

document.querySelectorAll(".preset").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.getElementById("opSelect").value = btn.dataset.op;
    document.getElementById("addrInput").value = btn.dataset.addr;
    if (btn.dataset.data) document.getElementById("wdataInput").value = btn.dataset.data;
    document.getElementById("wdataField").style.opacity = btn.dataset.op === "1" ? "1" : "0.4";
    sendCommand(true);
  });
});

document.getElementById("wdataField").style.opacity = "0.4";
resetSystem();

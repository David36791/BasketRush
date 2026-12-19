"use strict";

const element = (id) => document.getElementById(id);
const count = new Intl.NumberFormat("en-US");
const statusLabels = {
  overdue: "Overdue",
  shortage: "Shortage",
  review: "Data review",
  ready: "Ready to pack",
  in_transit: "In transit",
};
const pageSize = 8;
let orders = [];
let page = 0;
let selected = "";
let detailRequest = 0;
let supplierRequest = 0;

function node(tag, content, className) {
  const item = document.createElement(tag);
  if (content !== undefined) item.textContent = content;
  if (className) item.className = className;
  return item;
}

async function get(route, params = {}) {
  const search = new URLSearchParams(params);
  const response = await fetch(route + (search.size ? "?" + search : ""));
  if (!response.ok)
    throw new Error("The server returned HTTP " + response.status + ".");
  return response.json();
}

function displayDate(date) {
  if (!date) return "Unknown";
  return new Intl.DateTimeFormat("en-US", {
    month: "short",
    day: "numeric",
    year: "numeric",
    timeZone: "UTC",
  }).format(new Date(date.slice(0, 10) + "T00:00:00Z"));
}

function percent(numerator, denominator) {
  return denominator
    ? ((100 * numerator) / denominator).toFixed(1) + "%"
    : "No data";
}

const shapes = {
  "shopping-basket": [
    ["path", { d: "m15 11-1 9" }],
    ["path", { d: "m19 11-4-7" }],
    ["path", { d: "M2 11h20" }],
    [
      "path",
      { d: "m3.5 11 1.6 7.4a2 2 0 0 0 2 1.6h9.8a2 2 0 0 0 2-1.6l1.7-7.4" },
    ],
    ["path", { d: "M4.5 15.5h15" }],
    ["path", { d: "m5 11 4-7" }],
    ["path", { d: "m9 11 1 9" }],
  ],
  "layout-grid": [
    ["rect", { width: "7", height: "7", x: "3", y: "3", rx: "1" }],
    ["rect", { width: "7", height: "7", x: "14", y: "3", rx: "1" }],
    ["rect", { width: "7", height: "7", x: "14", y: "14", rx: "1" }],
    ["rect", { width: "7", height: "7", x: "3", y: "14", rx: "1" }],
  ],
  package: [
    [
      "path",
      {
        d: "M11 21.73a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73z",
      },
    ],
    ["path", { d: "M12 22V12" }],
    ["polyline", { points: "3.29 7 12 12 20.71 7" }],
    ["path", { d: "m7.5 4.27 9 5.15" }],
  ],
  boxes: [
    [
      "path",
      {
        d: "M2.97 12.92A2 2 0 0 0 2 14.63v3.24a2 2 0 0 0 .97 1.71l3 1.8a2 2 0 0 0 2.06 0L12 19v-5.5l-5-3z",
      },
    ],
    ["path", { d: "m7 16.5-4.74-2.85" }],
    ["path", { d: "m7 16.5 5-3" }],
    ["path", { d: "M7 16.5v5.17" }],
    [
      "path",
      {
        d: "M12 13.5V19l3.97 2.38a2 2 0 0 0 2.06 0l3-1.8a2 2 0 0 0 .97-1.71v-3.24a2 2 0 0 0-.97-1.71L17 10.5z",
      },
    ],
    ["path", { d: "m17 16.5-5-3" }],
    ["path", { d: "m17 16.5 4.74-2.85" }],
    ["path", { d: "M17 16.5v5.17" }],
    [
      "path",
      {
        d: "M7.97 4.42A2 2 0 0 0 7 6.13v4.37l5 3 5-3V6.13a2 2 0 0 0-.97-1.71l-3-1.8a2 2 0 0 0-2.06 0z",
      },
    ],
    ["path", { d: "M12 8 7.26 5.15" }],
    ["path", { d: "m12 8 4.74-2.85" }],
    ["path", { d: "M12 13.5V8" }],
  ],
  truck: [
    [
      "path",
      { d: "M14 18V6a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2v11a1 1 0 0 0 1 1h2" },
    ],
    ["path", { d: "M15 18H9" }],
    [
      "path",
      {
        d: "M19 18h2a1 1 0 0 0 1-1v-3.65a1 1 0 0 0-.22-.624l-3.48-4.35A1 1 0 0 0 17.52 8H14",
      },
    ],
    ["circle", { cx: "17", cy: "18", r: "2" }],
    ["circle", { cx: "7", cy: "18", r: "2" }],
  ],
  "cloud-sun": [
    ["path", { d: "M12 2v2" }],
    ["path", { d: "m4.93 4.93 1.41 1.41" }],
    ["path", { d: "M20 12h2" }],
    ["path", { d: "m19.07 4.93-1.41 1.41" }],
    ["path", { d: "M15.947 12.65a4 4 0 0 0-5.925-4.128" }],
    ["path", { d: "M13 22H7a5 5 0 1 1 4.9-6H13a3 3 0 0 1 0 6" }],
  ],
  warehouse: [
    ["path", { d: "M18 21V10a1 1 0 0 0-1-1H7a1 1 0 0 0-1 1v11" }],
    [
      "path",
      {
        d: "M22 19a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V8a2 2 0 0 1 1.132-1.803l7.95-3.974a2 2 0 0 1 1.837 0l7.948 3.974A2 2 0 0 1 22 8z",
      },
    ],
    ["path", { d: "M6 13h12" }],
    ["path", { d: "M6 17h12" }],
  ],
  "calendar-days": [
    ["path", { d: "M8 2v3" }],
    ["path", { d: "M16 2v3" }],
    ["rect", { x: "3", y: "3", width: "18", height: "18", rx: "2" }],
    ["path", { d: "M3 9h18" }],
    ["path", { d: "M8 13h.01" }],
    ["path", { d: "M12 13h.01" }],
    ["path", { d: "M16 13h.01" }],
    ["path", { d: "M8 17h.01" }],
    ["path", { d: "M12 17h.01" }],
    ["path", { d: "M16 17h.01" }],
  ],
  moon: [
    [
      "path",
      {
        d: "M20.985 12.486a9 9 0 1 1-9.473-9.472c.405-.022.617.46.402.803a6 6 0 0 0 8.268 8.268c.344-.215.825-.004.803.401",
      },
    ],
  ],
  sun: [
    ["circle", { cx: "12", cy: "12", r: "4" }],
    ["path", { d: "M12 2v2" }],
    ["path", { d: "M12 20v2" }],
    ["path", { d: "m4.93 4.93 1.41 1.41" }],
    ["path", { d: "m17.66 17.66 1.41 1.41" }],
    ["path", { d: "M2 12h2" }],
    ["path", { d: "M20 12h2" }],
    ["path", { d: "m6.34 17.66-1.41 1.41" }],
    ["path", { d: "m19.07 4.93-1.41 1.41" }],
  ],
  droplets: [
    [
      "path",
      {
        d: "M7 16.3c2.2 0 4-1.83 4-4.05 0-1.16-.57-2.26-1.71-3.19S7.29 6.75 7 5.3c-.29 1.45-1.14 2.84-2.29 3.76S3 11.1 3 12.25c0 2.22 1.8 4.05 4 4.05",
      },
    ],
    [
      "path",
      {
        d: "M12.56 6.6A11 11 0 0 0 14 3.02c.5 2.5 2 4.9 4 6.5s3 3.5 3 5.5a6.98 6.98 0 0 1-11.91 4.97",
      },
    ],
  ],
  "arrow-up-right": [
    ["path", { d: "M7 7h10v10" }],
    ["path", { d: "M7 17 17 7" }],
  ],
  "chevron-left": [["path", { d: "m15 18-6-6 6-6" }]],
  "chevron-right": [["path", { d: "m9 18 6-6-6-6" }]],
  clock: [
    ["circle", { cx: "12", cy: "12", r: "10" }],
    ["path", { d: "M12 6v6l4 2" }],
  ],
  "package-open": [
    ["path", { d: "M12 22v-9" }],
    [
      "path",
      {
        d: "M15.17 2.21a1.67 1.67 0 0 1 1.63 0L21 4.57a1.93 1.93 0 0 1 0 3.36L8.82 14.79a1.66 1.66 0 0 1-1.64 0L3 12.43a1.93 1.93 0 0 1 0-3.36z",
      },
    ],
    [
      "path",
      {
        d: "M20 13v3.87a2.06 2.06 0 0 1-1.11 1.83l-6 3.08a1.93 1.93 0 0 1-1.78 0l-6-3.08A2.06 2.06 0 0 1 4 16.87V13",
      },
    ],
    [
      "path",
      {
        d: "M21 12.43a1.93 1.93 0 0 0 0-3.36L8.83 2.2a1.64 1.64 0 0 0-1.63 0L3 4.57a1.93 1.93 0 0 0 0 3.36l12.18 6.86a1.64 1.64 0 0 0 1.63 0z",
      },
    ],
  ],
  "calendar-clock": [
    ["path", { d: "M16 2v3" }],
    ["path", { d: "M17 15.5v1.7l1 .625" }],
    [
      "path",
      { d: "M21 8.936V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h3.935" },
    ],
    ["path", { d: "M3 9h9.873" }],
    ["path", { d: "M8 2v3" }],
    ["circle", { cx: "17", cy: "17", r: "5" }],
  ],
};
function icon(name) {
  const ns = "http://www.w3.org/2000/svg";
  const graphic = document.createElementNS(ns, "svg");
  graphic.setAttribute("viewBox", "0 0 24 24");
  graphic.setAttribute("aria-hidden", "true");
  for (const [tag, attrs] of shapes[name]) {
    const shape = document.createElementNS(ns, tag);
    for (const [key, value] of Object.entries(attrs))
      shape.setAttribute(key, value);
    graphic.append(shape);
  }
  return graphic;
}
for (const holder of document.querySelectorAll("[data-icon]"))
  holder.replaceWith(icon(holder.dataset.icon));
function appearance(dark) {
  document.documentElement.dataset.theme = dark ? "dark" : "light";
  element("theme").replaceChildren(icon(dark ? "sun" : "moon"));
  element("theme").setAttribute(
    "aria-label",
    dark ? "Use light mode" : "Use dark mode",
  );
}
appearance(
  localStorage.getItem("br-theme")
    ? localStorage.getItem("br-theme") === "dark"
    : matchMedia("(prefers-color-scheme: dark)").matches,
);
element("theme").onclick = () => {
  appearance(document.documentElement.dataset.theme !== "dark");
  localStorage.setItem("br-theme", document.documentElement.dataset.theme);
};
const titles = {
  overview: "Warehouse briefing",
  orders: "Orders",
  inventory: "Inventory",
  suppliers: "Suppliers",
  weather: "Weather",
};
let snapshot,
  lots = [],
  days = 7;
function navigate() {
  const hash = location.hash.slice(1);
  const view = Object.hasOwn(titles, hash) ? hash : "overview";
  for (const section of document.querySelectorAll("[data-page]"))
    section.hidden = section.dataset.page !== view;
  for (const link of document.querySelectorAll("nav a")) {
    if (link.hash === "#" + view) link.setAttribute("aria-current", "page");
    else link.removeAttribute("aria-current");
  }
  element("title").textContent = titles[view];
  document.title = titles[view] + " | BasketRush";
  element("title").focus({ preventScroll: true });
  window.scrollTo(0, 0);
}
window.addEventListener("popstate", navigate);
function visit(view) {
  if (location.hash !== "#" + view) history.pushState(null, "", "#" + view);
  navigate();
}
function openOrders(status = "all", date = "") {
  element("filter").value = status;
  element("search").value = "";
  element("due").value = date;
  visit("orders");
  setOrderFilter();
}
function renderMetrics(m) {
  const cards = [
    [
      "clock",
      "red",
      "Overdue orders",
      m.Overdue,
      "Past delivery date",
      () => openOrders("overdue"),
    ],
    [
      "package-open",
      "orange",
      "Shortages",
      m.Shortage,
      "Orders missing parts",
      () => openOrders("shortage"),
    ],
    [
      "calendar-clock",
      "purple",
      "Expiring lots",
      m.Expiring,
      "Within 21 days",
      () => visit("inventory"),
    ],
    [
      "truck",
      "green",
      "Supplier on time",
      percent(m.OnTime, m.Delivered),
      count.format(m.Delivered) + " deliveries",
      () => visit("suppliers"),
    ],
  ];
  element("metrics").replaceChildren(
    ...cards.map(([symbol, tone, label, value, caption, action]) => {
      const card = node("button", undefined, "panel metric " + tone);
      const head = node("span", undefined, "metric-head");
      head.append(icon(symbol), label, icon("chevron-right"));
      card.append(head, node("strong", value), node("small", caption));
      card.onclick = action;
      return card;
    }),
  );
}
function renderChart() {
  if (!snapshot) return;
  const dates = Array.from({ length: days }, (_, i) => {
    const date = new Date(snapshot + "T00:00:00Z");
    date.setUTCDate(date.getUTCDate() + i + 1);
    return date.toISOString().slice(0, 10);
  });
  const groups = dates.map((date) =>
    orders.filter((o) => o.requested === date),
  );
  const ceiling = Math.max(
    10,
    Math.ceil(Math.max(...groups.map((g) => g.length)) / 10) * 10,
  );
  const chart = element("chart");
  chart.replaceChildren();
  for (let i = 0; i <= 4; i++) {
    const line = node("span", String((ceiling * i) / 4), "tick");
    line.style.bottom = i * 25 + "%";
    chart.append(line);
  }
  const total = groups.flat().length;
  const info = element("chart-info");
  const summary =
    total +
    " orders due " +
    displayDate(dates[0]).split(",")[0] +
    " \u2013 " +
    displayDate(dates.at(-1)).split(",")[0];
  info.textContent = summary;
  groups.forEach((group, i) => {
    const button = node("button", undefined, "column");
    const stack = node("span", undefined, "stack");
    const amounts = ["ready", "in_transit", "shortage"].map(
      (status) => group.filter((order) => order.status === status).length,
    );
    const other = group.length - amounts.reduce((sum, n) => sum + n, 0);
    if (other) amounts.push(other);
    amounts.forEach((n) => {
      const bar = node("span");
      bar.style.height = (100 * n) / ceiling + "%";
      stack.append(bar);
    });
    const date = dates[i];
    const label = displayDate(date).split(",")[0];
    const caption =
      label +
      " \xb7 " +
      amounts[0] +
      " ready, " +
      amounts[1] +
      " in transit, " +
      amounts[2] +
      " short" +
      (other ? ", " + other + " other" : "");
    button.setAttribute("aria-label", caption);
    button.onfocus = button.onmouseenter = () => (info.textContent = caption);
    button.onblur = button.onmouseleave = () => (info.textContent = summary);
    button.onclick = () => openOrders("all", date);
    button.append(stack, node("small", date.slice(-2)));
    chart.append(button);
  });
}
for (const button of element("range").children)
  button.onclick = () => {
    days = parseInt(button.textContent, 10);
    for (const item of element("range").children)
      item.setAttribute("aria-pressed", String(item === button));
    renderChart();
  };
function renderPriorities(suppliers) {
  const list = element("priorities");
  const priority = suppliers
    .filter(
      (s) =>
        s.targetPct != null &&
        s.delivered &&
        100 * s.onTime < s.targetPct * s.delivered &&
        s.pastDue,
    )
    .sort((a, b) => b.pastDue - a.pastDue)[0];
  function add(key, label, note, action) {
    const row = node("div", undefined, "task");
    const check = node("input");
    check.type = "checkbox";
    check.setAttribute("aria-label", "Mark reviewed: " + label);
    const storageKey = "BasketRush:" + snapshot + ":" + key;
    check.checked = localStorage.getItem(storageKey) === "yes";
    check.onchange = () => {
      if (check.checked) localStorage.setItem(storageKey, "yes");
      else localStorage.removeItem(storageKey);
      element("restore").hidden = !list.querySelector(":checked");
    };
    const open = node("button");
    const copy = node("span", label);
    copy.append(node("small", note));
    open.append(copy, icon("chevron-right"));
    open.onclick = action;
    row.append(check, open);
    list.append(row);
  }
  const late = orders.filter((o) => o.status === "overdue");
  if (late.length)
    add(
      "overdue",
      "Review " + late.length + " overdue orders",
      late
        .slice(0, 2)
        .map((o) => o.customer)
        .join(" \xb7 "),
      () => openOrders("overdue"),
    );
  if (priority)
    add(
      priority.id,
      "Call " +
        priority.name.toLowerCase().replace(/\b\w/g, (c) => c.toUpperCase()),
      priority.pastDue +
        " shipments past due \xb7 " +
        percent(priority.onTime, priority.delivered) +
        " on time vs. " +
        priority.targetPct +
        "% target",
      () => {
        visit("suppliers");
        showSupplier(priority, true);
      },
    );
  if (lots.length)
    add(
      "lots",
      "Check " + lots.length + " expiring lots",
      "First expiry " +
        displayDate(lots[0].expirationDate) +
        " \xb7 " +
        lots[0].name,
      () => {
        element("lot-search").value = "";
        renderLots();
        visit("inventory");
      },
    );
  element("restore").hidden = !list.querySelector(":checked");
  element("restore").onclick = () =>
    list.querySelectorAll(":checked").forEach((box) => box.click());
  if (!list.children.length) list.append(node("p", "No priorities available."));
}
function renderLots() {
  const term = element("lot-search").value.trim().toLowerCase();
  const filtered = lots.filter((lot) =>
    [lot.id, lot.name, lot.product].join(" ").toLowerCase().includes(term),
  );
  if (!filtered.length) {
    element("expiry-lots").replaceChildren(node("p", "No matching lots."));
    return;
  }
  table(
    element("expiry-lots"),
    ["Product", "Expires", "Quantity", "Lot ID"],
    filtered.map((lot) => {
      const item = node("button", lot.name || lot.product);
      item.onclick = () => {
        element("item").value = lot.product;
        element("pick").requestSubmit();
        element("item").focus();
      };
      return [
        item,
        displayDate(lot.expirationDate),
        count.format(lot.quantity) + " " + lot.uom,
        lot.id,
      ];
    }),
  );
}
let pickRequest = 0;
element("pick").onsubmit = async (event) => {
  event.preventDefault();
  const current = ++pickRequest;
  const result = element("lot-result");
  result.textContent = "Checking eligible lots\u2026";
  try {
    const { lot, productId, cutoffDate } = await get(
      "inventory/next-expiring-lot",
      {
        productId: element("item").value.trim().toUpperCase(),
        asOf: element("packing").value,
      },
    );
    if (current !== pickRequest) return;
    result.replaceChildren(
      node(
        "h3",
        productId +
          " \xb7 " +
          (lot
            ? count.format(lot.quantity) + " " + lot.uom
            : "No eligible stock"),
      ),
      node(
        "p",
        lot
          ? "Lot " + lot.id + " \xb7 Expires " + displayDate(lot.expirationDate)
          : "No positive stock expires after " + displayDate(cutoffDate),
      ),
    );
  } catch (error) {
    if (current === pickRequest)
      result.textContent = error.message.includes("404")
        ? "Unknown item. Check the item ID."
        : error.message;
  }
};
element("lot-search").oninput = renderLots;
function setOrderFilter() {
  page = 0;
  selected = "";
  detailRequest += 1;
  element("detail").replaceChildren(
    node("h2", "Order details"),
    node("p", "Choose an order to review its fulfillment status."),
  );
  renderQueue();
}

function renderQueue() {
  const filter = element("filter").value;
  const term = element("search").value.trim().toLowerCase();
  const due = element("due").value;
  const visible = orders.filter((order) => {
    if (due && order.requested !== due) return false;
    if (
      term &&
      ![order.customer, order.id].join(" ").toLowerCase().includes(term)
    )
      return false;
    if (filter === "all") return true;
    if (filter === "shortage") return order.hasShortage;
    if (filter === "action")
      return ["overdue", "shortage", "review"].includes(order.status);
    return order.status === filter;
  });
  const pageCount = Math.max(1, Math.ceil(visible.length / pageSize));
  element("prev").disabled = page === 0;
  element("next").disabled = page + 1 === pageCount;
  element("page").textContent = visible.length
    ? `Page ${page + 1} of ${pageCount} \u00b7 ${visible.length} orders`
    : "0 orders";
  const buttons = visible
    .slice(page * pageSize, (page + 1) * pageSize)
    .map((order) => {
      const button = node("button", undefined, "order");
      button.type = "button";
      button.dataset.order = order.id;
      button.setAttribute("aria-pressed", String(order.id === selected));
      button.append(
        node("strong", order.customer || order.id),
        node("small", displayDate(order.requested)),
        node("span", statusLabels[order.status], "status " + order.status),
      );
      button.addEventListener("click", () => {
        showOrder(order.id);
        if (matchMedia("(max-width: 760px)").matches)
          element("detail").scrollIntoView({ block: "start" });
      });
      return button;
    });
  if (buttons.length) showOrder(buttons[0].dataset.order);
  element("queue").replaceChildren(
    ...(buttons.length ? buttons : [node("p", "No orders in this view.")]),
  );
}

async function showOrder(id) {
  selected = id;
  for (const button of element("queue").querySelectorAll(
    "button[data-order]",
  )) {
    button.setAttribute("aria-pressed", String(button.dataset.order === id));
  }
  const request = ++detailRequest;
  const detail = element("detail");
  detail.replaceChildren(
    node("h2", "Order details"),
    node("p", "Loading order\u2026"),
  );
  try {
    const order = await get("orders", { id });
    if (request === detailRequest) renderOrder(order);
  } catch (error) {
    if (request === detailRequest)
      detail.append(node("p", error.message, "error"));
  }
}

function renderOrder(order) {
  const detail = element("detail");
  detail.replaceChildren(
    node("h2", order.customer || "Order details"),
    node("p", order.id, "muted"),
    node(
      "p",
      `Requested ${displayDate(order.requested)} \u00b7 Committed ${displayDate(order.committed)}`,
    ),
    node("p", statusLabels[order.status], "status " + order.status),
  );
  for (const line of order.lines) {
    const section = node("section", undefined, "detail-line");
    section.append(
      node("h3", line.name),
      node(
        "p",
        `${line.remaining} left to ship \u00b7 ${line.ready} can be packed now`,
      ),
    );
    if (line.dataIssue) section.append(node("p", line.dataIssue, "error"));
    for (const component of line.components) {
      const row = node("details", undefined, "component");
      row.append(
        node(
          "summary",
          `${component.name} \u00b7 ${component.needed} needed \u00b7 ${component.short ? component.short + " short" : component.available + " eligible"}`,
        ),
      );
      if (component.short) {
        row.open = true;
        const date = component.coverageDate;
        const advice = !date
          ? "Confirm replenishment timing with the supplier."
          : order.requested && date > order.requested
            ? "Ask the supplier about an earlier arrival or confirm a split delivery."
            : date === order.requested
              ? "Check whether same-day assembly and delivery are feasible."
              : "Confirm arrival before scheduling assembly.";
        row.append(
          node("p", advice),
          node("p", "Estimated coverage " + displayDate(date), "muted"),
        );
      }
      for (const lot of component.lots) {
        row.append(
          node(
            "p",
            `Pick ${lot.quantity} from lot ${lot.id} \u00b7 expires ${displayDate(lot.expires)}`,
          ),
        );
      }
      for (const inbound of component.replenishment) {
        row.append(
          node(
            "p",
            `${inbound.status === "planned" ? "Requested" : "In transit"} \u00b7 ${displayDate(inbound.date)} \u00b7 ${inbound.quantity} units \u00b7 Supplier ${inbound.supplier}`,
          ),
          node(
            "p",
            `PO ${inbound.purchaseOrder}${inbound.shipment ? " \u00b7 Shipment " + inbound.shipment : ""}`,
            "muted",
          ),
        );
      }
      section.append(row);
    }
    detail.append(section);
  }
}

function table(parent, headers, rows) {
  const wrap = node("div", undefined, "table-wrap");
  const tableNode = node("table");
  const header = node("tr");
  for (const name of headers) {
    const th = node("th", name);
    th.scope = "col";
    header.append(th);
  }
  const head = node("thead");
  head.append(header);
  const body = node("tbody");
  for (const data of rows) {
    const row = node("tr");
    for (const value of data) {
      const cell = node("td");
      if (value instanceof Node) cell.append(value);
      else cell.textContent = value;
      row.append(cell);
    }
    body.append(row);
  }
  tableNode.append(head, body);
  wrap.append(tableNode);
  parent.replaceChildren(wrap);
}

function renderSuppliers(suppliers) {
  const belowTarget = (s) =>
    s.targetPct != null &&
    s.delivered > 0 &&
    100 * s.onTime < s.targetPct * s.delivered;
  suppliers.sort(
    (a, b) =>
      (a.delivered ? a.onTime / a.delivered : 1) -
      (b.delivered ? b.onTime / b.delivered : 1),
  );
  table(
    element("suppliers"),
    [
      "Supplier \u00b7 late history",
      "On time",
      "Target",
      "Delivered",
      "In transit",
      "Past due",
    ],
    suppliers.map((supplier) => {
      const history = node("button", supplier.name);
      history.onclick = () => showSupplier(supplier, false);
      const pending = node("button", supplier.pastDue + " to review");
      pending.disabled = !supplier.pastDue;
      pending.setAttribute(
        "aria-label",
        supplier.name + " \u00b7 " + supplier.pastDue + " past due",
      );
      pending.onclick = () => showSupplier(supplier, true);
      const rate = node("span", percent(supplier.onTime, supplier.delivered));
      if (belowTarget(supplier)) {
        rate.className = "status shortage";
        rate.append(" \u2193");
      }
      if (supplier.delivered) {
        const track = node("span", undefined, "rate-track");
        const fill = node("span");
        fill.style.width = (100 * supplier.onTime) / supplier.delivered + "%";
        track.append(fill);
        rate.append(track);
      }
      return [
        history,
        rate,
        supplier.targetPct == null ? "\u2014" : supplier.targetPct + "%",
        supplier.delivered,
        supplier.inTransit,
        pending,
      ];
    }),
  );
}

async function showSupplier(supplier, pending) {
  const request = ++supplierRequest;
  const panel = element("supplier-detail");
  panel.hidden = false;
  const title = pending
    ? "past due \u00b7 confirm arrival dates"
    : "late deliveries";
  panel.replaceChildren(
    node("h3", supplier.name + " \u00b7 " + title),
    node("p", "Loading shipments\u2026"),
  );
  panel.focus({ preventScroll: true });
  panel.scrollIntoView({ block: "start" });
  try {
    const { rows } = await get("suppliers", {
      id: supplier.id,
      view: pending ? "pastDue" : "history",
    });
    if (request !== supplierRequest) return;
    panel.lastChild.remove();
    if (!rows.length) {
      panel.append(node("p", "No matching shipments."));
      return;
    }
    const details = node("div");
    const headers = [
      "Requested",
      "Component",
      "Qty",
      "Purchase order",
      "Shipment",
    ];
    if (!pending) headers.splice(1, 0, "Arrived");
    table(
      details,
      headers,
      rows.map((row) => {
        const cells = [
          displayDate(row.due),
          row.name || row.product,
          row.quantity,
          row.purchaseOrder,
          row.shipment,
        ];
        if (!pending) cells.splice(1, 0, displayDate(row.arrived));
        return cells;
      }),
    );
    panel.append(details);
  } catch (error) {
    if (request === supplierRequest)
      panel.lastChild.textContent = error.message;
  }
}

element("filter").addEventListener("change", setOrderFilter);
element("prev").addEventListener("click", () => {
  page -= 1;
  renderQueue();
});
element("next").addEventListener("click", () => {
  page += 1;
  renderQueue();
});

element("clear").onclick = () => openOrders();
element("due").onchange = setOrderFilter;
element("search").oninput = setOrderFilter;
element("forecast").onclick = () => visit("weather");
navigate();
Promise.allSettled([
  get("metrics"),
  get("orders"),
  get("suppliers"),
  get("inventory/expiring"),
]).then((results) => {
  const [metrics, queue, suppliers, inventory] = results.map(
    (result) => result.value,
  );
  const missing = ["metrics", "orders", "suppliers", "inventory"].filter(
    (_, i) => results[i].status === "rejected",
  );
  element("feedback").hidden = !missing.length;
  element("feedback").textContent = missing.length
    ? "Could not load " + missing.join(", ") + ". Refresh to retry."
    : "";
  snapshot = queue?.asOf || inventory?.asOf;
  if (snapshot) {
    element("snapshot").textContent = "Snapshot \xb7 " + displayDate(snapshot);
    element("packing").value = snapshot;
  }
  if (metrics) renderMetrics(metrics);
  if (queue) {
    orders = queue.orders;
    renderQueue();
    renderChart();
  }
  if (suppliers) renderSuppliers(suppliers.rows);
  if (inventory) {
    lots = inventory.lots;
    const products = new Map(lots.map((lot) => [lot.product, lot.name]));
    for (const [id, name] of products)
      element("products").append(new Option(name, id));
    element("expiry-status").textContent =
      lots.length +
      " lots through " +
      displayDate(inventory.cutoffDate) +
      " \xb7 Snapshot inventory";
    renderLots();
  }
  renderPriorities(suppliers?.rows || []);
});
const weatherTime = new Intl.DateTimeFormat("en-US", {
  dateStyle: "medium",
  timeStyle: "short",
  timeZone: "America/New_York",
});

async function renderWeather() {
  const panel = element("weather-reading");
  try {
    const weather = await get("weather");
    if (weather.freshness === "unavailable") {
      element("humidity").textContent = "\u2014";
      element("condition").textContent = "Waiting for a reading";
      element("observed").textContent = "";
      panel.replaceChildren(
        node("p", "Waiting for the first weather reading."),
      );
      return;
    }
    const reading = node("strong", count.format(weather.humidity) + "%");
    const stale = weather.freshness === "stale";
    const open = weather.issue && weather.issue.status !== "closed";
    element("humidity").textContent = reading.textContent;
    element("condition").textContent = stale
      ? "Stale observation"
      : open
        ? "High humidity alert"
        : weather.humidity >= weather.alertAt
          ? "Above alert threshold"
          : "Below " + weather.alertAt + "% alert level";
    element("observed").textContent =
      "Harrisburg \xb7 " +
      weatherTime.format(new Date(weather.observedAt)) +
      " ET";
    const detailsWereOpen = panel.querySelector("details")?.open;
    const summary = [
      stale ? "Stale reading" : "Observed",
      weatherTime.format(new Date(weather.observedAt)) + " ET",
    ];
    panel.replaceChildren(
      reading,
      node("p", summary.join(" \u00b7 "), stale ? "status shortage" : "muted"),
      node(
        "p",
        `Alert at ${weather.alertAt}% or above \u00b7 Clears below ${weather.clearBelow}%`,
        "muted",
      ),
    );
    const meter = node("meter");
    meter.max = 100;
    meter.high = weather.alertAt;
    meter.optimum = 0;
    meter.value = weather.humidity;
    meter.setAttribute("aria-label", "Outdoor relative humidity (%)");
    panel.append(meter);
    if (weather.issue) {
      const issue = node("details");
      issue.open = Boolean(detailsWereOpen);
      const observed = weather.issue.observation;
      issue.append(
        node(
          "summary",
          open
            ? "High humidity alert is open"
            : "Latest humidity alert is resolved",
          open ? "status shortage" : "",
        ),
        node(
          "p",
          `${weather.issue.id} \u00b7 ${weatherTime.format(new Date(observed.observedAt))} ET \u00b7 Triggered at ${observed.relativeHumidity}% (threshold ${observed.alertAt}%)`,
        ),
      );
      const issueLink = node("a", "Open SCO Issue Management");
      const workbench = new URL(location.href);
      workbench.port = "3000";
      workbench.pathname = "/workbench";
      workbench.search = "?view=issue-management";
      workbench.hash = "";
      issueLink.href = workbench.href;
      issueLink.target = "_blank";
      issueLink.rel = "noopener";
      issue.append(issueLink);
      panel.append(issue);
    } else if (!stale) {
      panel.append(node("p", "No active humidity alert."));
    }
  } catch {
    element("condition").textContent = "Weather unavailable";
    element("humidity").textContent = "\u2014";
    element("observed").textContent = "";
    panel.replaceChildren(node("p", "Weather temporarily unavailable."));
  }
}

renderWeather();
window.setInterval(renderWeather, 60000);

// Draw a winter warehouse at dusk behind the live observation.
function drawWarehouse() {
  const ctx = document.querySelector("canvas").getContext("2d");
  ctx.scale(2, 2);
  const sky = ctx.createLinearGradient(0, 0, 0, 400);
  for (const [position, color] of [
    [0, "#153c82"],
    [0.36, "#4966ab"],
    [0.59, "#ed9d95"],
    [0.69, "#ffe0a8"],
    [1, "#425590"],
  ])
    sky.addColorStop(position, color);
  function rect(x, y, w, h, color) {
    ctx.fillStyle = color;
    ctx.fillRect(x, y, w, h);
  }
  function shape(color, ...points) {
    ctx.fillStyle = color;
    ctx.beginPath();
    for (const [x, y] of points) ctx.lineTo(x, y);
    ctx.closePath();
    ctx.fill();
  }
  function dot(x, y, r, color) {
    ctx.beginPath();
    ctx.arc(x, y, r, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();
  }
  rect(0, 0, 480, 400, sky);
  let seed = 47;
  function random() {
    seed = (seed * 16807) % 2147483647;
    return seed / 2147483647;
  }
  for (let i = 0; i < 95; i++)
    dot(random() * 480, random() * 212, 0.3 + random() * 0.85, "#ffffff80");
  ctx.shadowColor = "#ffe9b0";
  ctx.shadowBlur = 42;
  dot(376, 132, 24, "#fff5d9");
  ctx.shadowBlur = 0;
  function tree(x, y, h, color) {
    rect(x - h * 0.024, y - h * 0.35, h * 0.048, h * 0.35, color);
    for (let i = 0; i < 6; i++) {
      const width = h * (0.072 + i * 0.025),
        top = y - h + i * h * 0.123;
      shape(
        color,
        [x, top],
        [x - width, top + h * 0.31],
        [x, top + h * 0.27],
        [x + width, top + h * 0.31],
      );
    }
  }
  for (const [level, color] of [
    [226, "#987fa2"],
    [248, "#646c9e"],
    [274, "#374e83"],
  ]) {
    const ridge = [];
    for (let x = 0; x <= 484; x += 4) {
      const y =
        level +
        Math.sin(x * 0.014 + level) * 16 +
        Math.sin(x * 0.035 + level) * 6 +
        random() * 3;
      ridge.push([x, y]);
      if (level > 230) tree(x, y + 3, 6 + random() * 18, color);
    }
    shape(color, ...ridge, [480, 400], [0, 400]);
  }
  rect(0, 300, 480, 100, "#afc6ed");
  shape("#d9e4fc", [0, 290], [240, 319], [480, 283], [480, 320], [0, 353]);
  rect(116, 254, 172, 62, "#374475");
  rect(288, 254, 102, 62, "#1f3057");
  shape("#dceaff", [108, 254], [188, 224], [341, 224], [397, 254]);
  shape("#485989", [280, 254], [341, 228], [395, 254]);
  for (let x = 125; x < 280; x += 12) rect(x, 265, 8, 10, "#ffcf89");
  for (let x = 140; x < 276; x += 46) {
    rect(x, 283, 34, 33, "#16274b");
    rect(x + 2, 285, 30, 30, "#6885b7");
    for (let i = 0; i < 5; i++) rect(x + 2, 288 + i * 6, 30, 1, "#3c5784");
    rect(x + 11, 279, 12, 2, "#ffce76");
  }
  for (let x = 298; x < 380; x += 16) rect(x, 263, 11, 14, "#ffc57c");
  rect(315, 287, 22, 29, "#f5a967");
  for (let i = 0; i < 28; i++) {
    const x = random() * 480;
    if (x < 109 || x > 393)
      tree(x, 315 + random() * 31, 45 + random() * 102, "#1c355b");
  }
  rect(203, 300, 69, 29, "#f0f4ff");
  rect(205, 325, 66, 5, "#8da7cb");
  shape("#e46047", [272, 308], [291, 308], [301, 321], [301, 331], [272, 331]);
  shape("#203659", [276, 311], [289, 311], [296, 320], [276, 320]);
  rect(206, 329, 91, 4, "#18294c");
  for (const x of [218, 257, 287]) {
    dot(x, 332, 6, "#18294c");
    dot(x, 332, 2.5, "#93aed0");
  }
  rect(297, 323, 5, 4, "#ffe892");
  shape(
    "#192f58",
    [0, 329],
    [143, 358],
    [348, 350],
    [480, 328],
    [480, 400],
    [0, 400],
  );
  for (const x of [22, 52, 437, 465])
    tree(x, 377, 100 + random() * 80, "#102951");
}
drawWarehouse();

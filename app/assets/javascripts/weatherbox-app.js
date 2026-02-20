/**
 * WeatherBox main application shell.
 * Manages the tab bar, panel visibility, and resizable layout.
 */
class WeatherboxApp extends HTMLElement {
  static PANELS = [
    { id: "weather", label: "Weather", icon: "cloud-sun" },
    { id: "map", label: "Map", icon: "map" },
    { id: "calendar", label: "Calendar", icon: "calendar" },
  ];

  static STORAGE_KEY = "weatherbox-layout";

  constructor() {
    super();
    this.attachShadow({ mode: "open" });
    this._dragState = null;

    // Restore persisted layout or fall back to defaults
    const saved = this._loadLayout();
    this._activePanels = saved
      ? new Set(saved.activePanels)
      : new Set(["weather"]);
    this._panelSizes = saved?.panelSizes || {}; // panel id -> flex ratio
  }

  connectedCallback() {
    this._render();
    this._setupEventListeners();
  }

  get settings() {
    const el = document.getElementById("weatherbox-settings");
    if (!el) return {};
    try {
      return JSON.parse(el.textContent);
    } catch {
      return {};
    }
  }

  _render() {
    const activePanels = WeatherboxApp.PANELS.filter((p) =>
      this._activePanels.has(p.id)
    );

    this.shadowRoot.innerHTML = `
      <style>
        :host {
          display: flex;
          flex-direction: column;
          width: 100vw;
          height: 100vh;
          background: var(--wb-bg, #0f1724);
          color: var(--wb-text, #e2e8f0);
          font-family: var(--wb-font, sans-serif);
        }

        /* Tab bar */
        .tab-bar {
          display: flex;
          gap: 2px;
          padding: 6px 12px;
          background: var(--wb-surface, #1a2332);
          border-bottom: 1px solid var(--wb-border, #2d3d52);
          flex-shrink: 0;
        }

        .tab-btn {
          display: flex;
          align-items: center;
          gap: 8px;
          padding: 10px 20px;
          border: 1px solid transparent;
          border-radius: 6px;
          background: transparent;
          color: var(--wb-text-muted, #8899aa);
          font-family: inherit;
          font-size: 14px;
          font-weight: 500;
          cursor: pointer;
          transition: all 0.15s ease;
          user-select: none;
          -webkit-tap-highlight-color: transparent;
          min-height: 44px;
          min-width: 44px;
        }

        .tab-btn:hover {
          background: var(--wb-surface-raised, #243044);
          color: var(--wb-text, #e2e8f0);
        }

        .tab-btn.active {
          background: var(--wb-tab-active-bg, #243044);
          border-color: var(--wb-accent, #60a5fa);
          color: var(--wb-accent, #60a5fa);
        }

        .tab-btn svg {
          width: 18px;
          height: 18px;
        }

        .tab-spacer {
          flex: 1;
        }

        .app-title {
          display: flex;
          align-items: center;
          font-size: 16px;
          font-weight: 600;
          color: var(--wb-text-muted, #8899aa);
          letter-spacing: 0.5px;
        }

        /* Panel container */
        .panel-container {
          flex: 1;
          display: flex;
          flex-direction: column;
          overflow: hidden;
          min-height: 0;
        }

        .panel-wrapper {
          overflow: hidden;
          min-height: 60px;
          position: relative;
        }

        .panel-wrapper > * {
          width: 100%;
          height: 100%;
        }

        /* Resize handle between panels */
        .resize-handle {
          height: 6px;
          background: var(--wb-border, #2d3d52);
          cursor: row-resize;
          flex-shrink: 0;
          position: relative;
          transition: background 0.15s ease;
          touch-action: none;
        }

        .resize-handle:hover,
        .resize-handle.dragging {
          background: var(--wb-divider-hover, #60a5fa);
        }

        .resize-handle::after {
          content: "";
          position: absolute;
          left: 50%;
          top: 50%;
          transform: translate(-50%, -50%);
          width: 30px;
          height: 3px;
          border-radius: 2px;
          background: var(--wb-text-muted, #8899aa);
          opacity: 0.5;
        }

        /* Empty state */
        .empty-state {
          display: flex;
          flex: 1;
          align-items: center;
          justify-content: center;
          color: var(--wb-text-muted, #8899aa);
          font-size: 18px;
        }
      </style>

      <div class="tab-bar">
        <span class="app-title">WEATHERBOX</span>
        <span class="tab-spacer"></span>
        ${WeatherboxApp.PANELS.map(
          (p) => `
          <button class="tab-btn ${this._activePanels.has(p.id) ? "active" : ""}"
                  data-panel="${p.id}"
                  aria-pressed="${this._activePanels.has(p.id)}">
            ${this._getIcon(p.icon)}
            <span>${p.label}</span>
          </button>
        `
        ).join("")}
      </div>

      <div class="panel-container">
        ${
          activePanels.length === 0
            ? '<div class="empty-state">Select a panel to display</div>'
            : this._renderPanels(activePanels)
        }
      </div>
    `;
  }

  _renderPanels(panels) {
    const defaultFlex = 1 / panels.length;
    return panels
      .map((panel, i) => {
        const flex = this._panelSizes[panel.id] || defaultFlex;
        const panelHtml = `
        <div class="panel-wrapper" data-panel-id="${panel.id}" style="flex: ${flex}">
          ${this._getPanelElement(panel.id)}
        </div>
      `;
        // Add resize handle between panels (not after the last one)
        if (i < panels.length - 1) {
          return (
            panelHtml +
            `<div class="resize-handle" data-above="${panel.id}" data-below="${panels[i + 1].id}"></div>`
          );
        }
        return panelHtml;
      })
      .join("");
  }

  _getPanelElement(id) {
    switch (id) {
      case "weather":
        return "<weather-panel></weather-panel>";
      case "map":
        return "<map-panel></map-panel>";
      case "calendar":
        return "<calendar-panel></calendar-panel>";
      default:
        return "";
    }
  }

  _getIcon(name) {
    // Simple SVG icons for the tab bar
    const icons = {
      "cloud-sun": `<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2v2"/><path d="m4.93 4.93 1.41 1.41"/><path d="M20 12h2"/><path d="m19.07 4.93-1.41 1.41"/><path d="M15.947 12.65a4 4 0 0 0-5.925-4.128"/><path d="M13 22H7a5 5 0 1 1 4.9-6H13a3 3 0 0 1 0 6Z"/></svg>`,
      map: `<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="3 6 9 3 15 6 21 3 21 18 15 21 9 18 3 21"/><line x1="9" x2="9" y1="3" y2="18"/><line x1="15" x2="15" y1="6" y2="21"/></svg>`,
      calendar: `<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect width="18" height="18" x="3" y="4" rx="2" ry="2"/><line x1="16" x2="16" y1="2" y2="6"/><line x1="8" x2="8" y1="2" y2="6"/><line x1="3" x2="21" y1="10" y2="10"/></svg>`,
    };
    return icons[name] || "";
  }

  _saveLayout() {
    try {
      localStorage.setItem(
        WeatherboxApp.STORAGE_KEY,
        JSON.stringify({
          activePanels: [...this._activePanels],
          panelSizes: this._panelSizes,
        })
      );
    } catch {
      // localStorage may be unavailable (private browsing, quota, etc.)
    }
  }

  _loadLayout() {
    try {
      const raw = localStorage.getItem(WeatherboxApp.STORAGE_KEY);
      if (!raw) return null;
      const data = JSON.parse(raw);
      // Validate: activePanels must be a non-empty array of known panel ids
      const knownIds = new Set(WeatherboxApp.PANELS.map((p) => p.id));
      const panels = data.activePanels?.filter((id) => knownIds.has(id));
      if (!panels || panels.length === 0) return null;
      return {
        activePanels: panels,
        panelSizes: typeof data.panelSizes === "object" ? data.panelSizes : {},
      };
    } catch {
      return null;
    }
  }

  _setupEventListeners() {
    // Tab toggle buttons
    this.shadowRoot.querySelectorAll(".tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        const panelId = btn.dataset.panel;
        if (this._activePanels.has(panelId)) {
          // Don't allow deselecting the last panel
          if (this._activePanels.size > 1) {
            this._activePanels.delete(panelId);
          }
        } else {
          this._activePanels.add(panelId);
        }
        // Reset sizes when panel count changes
        this._panelSizes = {};
        this._saveLayout();
        this._render();
        this._setupEventListeners();
      });
    });

    // Resize handles (mouse + touch)
    this.shadowRoot.querySelectorAll(".resize-handle").forEach((handle) => {
      const startDrag = (startY) => {
        const aboveId = handle.dataset.above;
        const belowId = handle.dataset.below;
        const aboveEl = this.shadowRoot.querySelector(
          `[data-panel-id="${aboveId}"]`
        );
        const belowEl = this.shadowRoot.querySelector(
          `[data-panel-id="${belowId}"]`
        );
        if (!aboveEl || !belowEl) return;

        const container = this.shadowRoot.querySelector(".panel-container");
        const totalHeight = container.clientHeight;
        const startAboveHeight = aboveEl.clientHeight;
        const startBelowHeight = belowEl.clientHeight;

        handle.classList.add("dragging");

        const onMove = (currentY) => {
          const delta = currentY - startY;
          const newAbove = Math.max(60, startAboveHeight + delta);
          const newBelow = Math.max(60, startBelowHeight - delta);

          // Convert to flex ratios
          const total = newAbove + newBelow;
          this._panelSizes[aboveId] = newAbove / total;
          this._panelSizes[belowId] = newBelow / total;

          aboveEl.style.flex = this._panelSizes[aboveId];
          belowEl.style.flex = this._panelSizes[belowId];
        };

        const onEnd = () => {
          handle.classList.remove("dragging");
          document.removeEventListener("mousemove", onMouseMove);
          document.removeEventListener("mouseup", onEnd);
          document.removeEventListener("touchmove", onTouchMove);
          document.removeEventListener("touchend", onEnd);
          this._saveLayout();
        };

        const onMouseMove = (e) => onMove(e.clientY);
        const onTouchMove = (e) => onMove(e.touches[0].clientY);

        document.addEventListener("mousemove", onMouseMove);
        document.addEventListener("mouseup", onEnd);
        document.addEventListener("touchmove", onTouchMove, {
          passive: true,
        });
        document.addEventListener("touchend", onEnd);
      };

      handle.addEventListener("mousedown", (e) => {
        e.preventDefault();
        startDrag(e.clientY);
      });

      handle.addEventListener(
        "touchstart",
        (e) => {
          startDrag(e.touches[0].clientY);
        },
        { passive: true }
      );
    });
  }
}

customElements.define("weatherbox-app", WeatherboxApp);

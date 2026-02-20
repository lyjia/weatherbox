/**
 * Calendar and clock panel web component.
 * Shows current time, world clocks for configured timezones,
 * and a calendar placeholder (Google Calendar integration requires OAuth setup).
 */
class CalendarPanel extends HTMLElement {
  constructor() {
    super();
    this.attachShadow({ mode: "open" });
    this._clockInterval = null;
    this._currentDay = new Date().getDate();
  }

  connectedCallback() {
    this._render();
    this._startClock();
  }

  disconnectedCallback() {
    this._stopClock();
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

  _startClock() {
    this._updateClocks();
    this._clockInterval = setInterval(() => this._updateClocks(), 1000);
  }

  _stopClock() {
    if (this._clockInterval) {
      clearInterval(this._clockInterval);
      this._clockInterval = null;
    }
  }

  _updateClocks() {
    const now = new Date();

    // Detect day rollover and re-render the full panel (calendar grid, date)
    const day = now.getDate();
    if (day !== this._currentDay) {
      this._currentDay = day;
      this._stopClock();
      this._render();
      this._startClock();
      return;
    }

    // Update main clock
    const mainTime = this.shadowRoot.getElementById("main-time");
    const mainDate = this.shadowRoot.getElementById("main-date");
    const mainSeconds = this.shadowRoot.getElementById("main-seconds");

    if (mainTime) {
      mainTime.textContent = now.toLocaleTimeString([], {
        hour: "2-digit",
        minute: "2-digit",
        hour12: true,
      }).replace(/\s?(AM|PM)/, '');
    }
    if (mainSeconds) {
      const period = now.getHours() >= 12 ? "PM" : "AM";
      mainSeconds.textContent = `:${String(now.getSeconds()).padStart(2, "0")} ${period}`;
    }
    if (mainDate) {
      mainDate.textContent = now.toLocaleDateString([], {
        weekday: "long",
        month: "long",
        day: "numeric",
        year: "numeric",
      });
    }

    // Update world clocks
    const settings = this.settings;
    const worldClocks = settings.calendar?.world_clocks || [];
    worldClocks.forEach((wc, i) => {
      const el = this.shadowRoot.getElementById(`world-clock-${i}`);
      if (el) {
        try {
          el.textContent = now.toLocaleTimeString([], {
            timeZone: wc.timezone,
            hour: "2-digit",
            minute: "2-digit",
            hour12: true,
          });
        } catch {
          el.textContent = "--:--";
        }
      }
    });
  }

  _render() {
    const settings = this.settings;
    const worldClocks = settings.calendar?.world_clocks || [];

    // Generate upcoming days for the mini calendar
    const today = new Date();
    const calendarDays = this._generateCalendarMonth(today);

    this.shadowRoot.innerHTML = `
      <style>${this._styles()}</style>
      <div class="calendar-container">
        <div class="clock-section">
          <div class="main-clock">
            <span id="main-time" class="main-time"></span>
            <span id="main-seconds" class="main-seconds"></span>
          </div>
          <div id="main-date" class="main-date"></div>

          ${
            worldClocks.length > 0
              ? `
            <div class="world-clocks">
              ${worldClocks
                .map(
                  (wc, i) => `
                <div class="world-clock-item">
                  <span class="wc-label">${wc.label}</span>
                  <span class="wc-time" id="world-clock-${i}">--:--</span>
                </div>
              `
                )
                .join("")}
            </div>
          `
              : ""
          }
        </div>

        <div class="section">
          <div class="section-title">Calendar</div>
          <div class="mini-calendar">
            <div class="cal-header">
              ${["S", "M", "T", "W", "T", "F", "S"]
                .map((d) => `<span class="cal-day-header">${d}</span>`)
                .join("")}
            </div>
            <div class="cal-grid">
              ${calendarDays
                .map(
                  (d) => `
                <span class="cal-day ${d.isToday ? "today" : ""} ${d.isCurrentMonth ? "" : "other-month"}">${d.day}</span>
              `
                )
                .join("")}
            </div>
          </div>
        </div>

        <div class="section events-section">
          <div class="section-title">Upcoming Events</div>
          <div class="events-placeholder">
            <div class="placeholder-icon">
              <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">
                <rect width="18" height="18" x="3" y="4" rx="2" ry="2"/>
                <line x1="16" x2="16" y1="2" y2="6"/><line x1="8" x2="8" y1="2" y2="6"/>
                <line x1="3" x2="21" y1="10" y2="10"/>
                <path d="m9 16 2 2 4-4"/>
              </svg>
            </div>
            <div class="placeholder-text">
              Google Calendar integration requires OAuth setup.
              <br>Configure <code>calendar.google_calendar_id</code> in settings.json.
            </div>
          </div>
        </div>
      </div>
    `;
  }

  _generateCalendarMonth(date) {
    const year = date.getFullYear();
    const month = date.getMonth();
    const today = date.getDate();

    const firstDay = new Date(year, month, 1);
    const lastDay = new Date(year, month + 1, 0);
    const startDow = firstDay.getDay();
    const daysInMonth = lastDay.getDate();

    const days = [];

    // Previous month padding
    const prevLastDay = new Date(year, month, 0).getDate();
    for (let i = startDow - 1; i >= 0; i--) {
      days.push({
        day: prevLastDay - i,
        isToday: false,
        isCurrentMonth: false,
      });
    }

    // Current month
    for (let d = 1; d <= daysInMonth; d++) {
      days.push({ day: d, isToday: d === today, isCurrentMonth: true });
    }

    // Next month padding to fill the grid
    const remaining = 42 - days.length; // 6 rows x 7 cols
    for (let d = 1; d <= remaining; d++) {
      days.push({ day: d, isToday: false, isCurrentMonth: false });
    }

    return days;
  }

  _styles() {
    return `
      :host {
        display: block;
        width: 100%;
        height: 100%;
        overflow-y: auto;
        overflow-x: hidden;
      }

      .calendar-container {
        padding: 16px;
        display: flex;
        gap: 16px;
        height: 100%;
        box-sizing: border-box;
        align-items: stretch;
      }

      /* Clock section */
      .clock-section {
        background: var(--wb-surface, #1a2332);
        border-radius: 10px;
        padding: 20px;
        text-align: center;
        flex-shrink: 0;
      }

      .main-clock {
        display: flex;
        align-items: baseline;
        justify-content: center;
        gap: 2px;
      }

      .main-time {
        font-size: 64px;
        font-weight: 200;
        letter-spacing: -2px;
        line-height: 1;
      }

      .main-seconds {
        font-size: 20px;
        color: var(--wb-text-muted, #8899aa);
        font-weight: 300;
      }

      .main-date {
        font-size: 16px;
        color: var(--wb-text-muted, #8899aa);
        margin-top: 8px;
      }

      .world-clocks {
        display: flex;
        justify-content: center;
        gap: 24px;
        margin-top: 16px;
        padding-top: 16px;
        border-top: 1px solid var(--wb-border, #2d3d52);
      }

      .world-clock-item {
        display: flex;
        flex-direction: column;
        align-items: center;
        gap: 4px;
      }

      .wc-label {
        font-size: 11px;
        font-weight: 600;
        text-transform: uppercase;
        letter-spacing: 1px;
        color: var(--wb-text-muted, #8899aa);
      }

      .wc-time {
        font-size: 18px;
        font-weight: 400;
      }

      /* Sections */
      .section {
        background: var(--wb-surface, #1a2332);
        border-radius: 10px;
        padding: 14px;
        flex-shrink: 0;
      }

      .events-section {
        flex: 1;
        flex-shrink: 1;
        min-width: 0;
      }

      .section-title {
        font-size: 13px;
        font-weight: 600;
        text-transform: uppercase;
        letter-spacing: 0.5px;
        color: var(--wb-text-muted, #8899aa);
        margin-bottom: 10px;
      }

      /* Mini calendar */
      .mini-calendar {
        font-size: 14px;
      }

      .cal-header, .cal-grid {
        display: grid;
        grid-template-columns: repeat(7, 1fr);
        gap: 2px;
        text-align: center;
      }

      .cal-day-header {
        font-size: 11px;
        font-weight: 600;
        color: var(--wb-text-muted, #8899aa);
        padding: 4px 0;
      }

      .cal-day {
        padding: 6px 2px;
        border-radius: 6px;
        font-size: 13px;
      }

      .cal-day.today {
        background: var(--wb-accent, #60a5fa);
        color: #0f1724;
        font-weight: 700;
      }

      .cal-day.other-month {
        color: var(--wb-border, #2d3d52);
      }

      /* Events placeholder */
      .events-placeholder {
        display: flex;
        flex-direction: column;
        align-items: center;
        gap: 8px;
        padding: 12px;
        text-align: center;
      }

      .placeholder-icon {
        color: var(--wb-border, #2d3d52);
      }

      .placeholder-text {
        font-size: 13px;
        color: var(--wb-text-muted, #8899aa);
        line-height: 1.5;
      }

      .placeholder-text code {
        color: var(--wb-accent, #60a5fa);
        background: var(--wb-surface-raised, #243044);
        padding: 2px 6px;
        border-radius: 4px;
        font-size: 12px;
      }
    `;
  }
}

customElements.define("calendar-panel", CalendarPanel);

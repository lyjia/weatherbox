/**
 * Weather panel web component.
 * Displays current weather, hourly forecast, and daily forecast
 * for the primary location and condensed data for additional locations.
 */
class WeatherPanel extends HTMLElement {
  // WMO weather codes -> description and emoji
  /** Interval between automatic weather refreshes, in milliseconds. */
  static REFRESH_INTERVAL_MS = 30 * 60 * 1000; // 30 minutes

  static WEATHER_CODES = {
    0: { desc: "Clear", emoji: "\u2600\ufe0f" },
    1: { desc: "Mostly Clear", emoji: "\ud83c\udf24\ufe0f" },
    2: { desc: "Partly Cloudy", emoji: "\u26c5" },
    3: { desc: "Overcast", emoji: "\u2601\ufe0f" },
    45: { desc: "Foggy", emoji: "\ud83c\udf2b\ufe0f" },
    48: { desc: "Rime Fog", emoji: "\ud83c\udf2b\ufe0f" },
    51: { desc: "Light Drizzle", emoji: "\ud83c\udf26\ufe0f" },
    53: { desc: "Drizzle", emoji: "\ud83c\udf26\ufe0f" },
    55: { desc: "Heavy Drizzle", emoji: "\ud83c\udf26\ufe0f" },
    61: { desc: "Light Rain", emoji: "\ud83c\udf27\ufe0f" },
    63: { desc: "Rain", emoji: "\ud83c\udf27\ufe0f" },
    65: { desc: "Heavy Rain", emoji: "\ud83c\udf27\ufe0f" },
    66: { desc: "Freezing Rain", emoji: "\ud83c\udf27\ufe0f" },
    67: { desc: "Heavy Freezing Rain", emoji: "\ud83c\udf27\ufe0f" },
    71: { desc: "Light Snow", emoji: "\ud83c\udf28\ufe0f" },
    73: { desc: "Snow", emoji: "\ud83c\udf28\ufe0f" },
    75: { desc: "Heavy Snow", emoji: "\ud83c\udf28\ufe0f" },
    77: { desc: "Snow Grains", emoji: "\ud83c\udf28\ufe0f" },
    80: { desc: "Light Showers", emoji: "\ud83c\udf26\ufe0f" },
    81: { desc: "Showers", emoji: "\ud83c\udf27\ufe0f" },
    82: { desc: "Heavy Showers", emoji: "\ud83c\udf27\ufe0f" },
    85: { desc: "Snow Showers", emoji: "\ud83c\udf28\ufe0f" },
    86: { desc: "Heavy Snow Showers", emoji: "\ud83c\udf28\ufe0f" },
    95: { desc: "Thunderstorm", emoji: "\u26c8\ufe0f" },
    96: { desc: "Thunderstorm + Hail", emoji: "\u26c8\ufe0f" },
    99: { desc: "Severe Thunderstorm", emoji: "\u26c8\ufe0f" },
  };

  constructor() {
    super();
    this.attachShadow({ mode: "open" });
    this._data = null;
    this._loading = true;
    this._error = null;
    this._refreshInterval = null;
    this._midnightTimeout = null;
  }

  connectedCallback() {
    this._renderLoading();
    this._fetchWeather();
    this._startRefreshTimers();
  }

  disconnectedCallback() {
    this._stopRefreshTimers();
  }

  _startRefreshTimers() {
    // Periodic refresh
    this._refreshInterval = setInterval(
      () => this._fetchWeather(),
      WeatherPanel.REFRESH_INTERVAL_MS
    );

    // Schedule a refresh at the next midnight (day rollover)
    this._scheduleMidnightRefresh();
  }

  _stopRefreshTimers() {
    if (this._refreshInterval) {
      clearInterval(this._refreshInterval);
      this._refreshInterval = null;
    }
    if (this._midnightTimeout) {
      clearTimeout(this._midnightTimeout);
      this._midnightTimeout = null;
    }
  }

  _scheduleMidnightRefresh() {
    const now = new Date();
    const midnight = new Date(now);
    midnight.setDate(midnight.getDate() + 1);
    midnight.setHours(0, 0, 0, 0);
    const msUntilMidnight = midnight - now;

    this._midnightTimeout = setTimeout(() => {
      this._fetchWeather();
      this._scheduleMidnightRefresh();
    }, msUntilMidnight);
  }

  async _fetchWeather() {
    try {
      const resp = await fetch("/api/weather");
      if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
      this._data = await resp.json();
      this._loading = false;
      this._render();
    } catch (e) {
      this._loading = false;
      this._error = e.message;
      this._renderError();
    }
  }

  _getWeatherInfo(code) {
    return (
      WeatherPanel.WEATHER_CODES[code] || { desc: "Unknown", emoji: "\u2753" }
    );
  }

  _formatTemp(temp) {
    if (temp == null) return "--";
    return `${Math.round(temp)}\u00b0`;
  }

  _formatHour(isoString) {
    const d = new Date(isoString);
    const h = d.getHours();
    if (h === 0) return "12a";
    if (h < 12) return `${h}a`;
    if (h === 12) return "12p";
    return `${h - 12}p`;
  }

  _formatDay(isoString) {
    const d = new Date(isoString + "T00:00:00");
    const days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    return days[d.getDay()];
  }

  _renderLoading() {
    this.shadowRoot.innerHTML = `
      <style>${this._styles()}</style>
      <div class="loading">Loading weather data...</div>
    `;
  }

  _renderError() {
    this.shadowRoot.innerHTML = `
      <style>${this._styles()}</style>
      <div class="error">
        <div>Unable to load weather</div>
        <div class="error-detail">${this._error}</div>
        <button class="retry-btn" id="retry">Retry</button>
      </div>
    `;
    this.shadowRoot
      .getElementById("retry")
      .addEventListener("click", () => {
        this._loading = true;
        this._error = null;
        this._renderLoading();
        this._fetchWeather();
      });
  }

  _render() {
    if (!this._data) return;

    const primary = this._data.primary;
    const additional = this._data.additional || [];

    this.shadowRoot.innerHTML = `
      <style>${this._styles()}</style>
      <div class="weather-container">
        <div class="top-row">
          ${this._renderCurrent(primary)}
          ${this._renderHourly(primary)}
        </div>
        <div class="bottom-row">
          ${this._renderDaily(primary)}
          ${additional.length > 0 ? this._renderAdditional(additional) : ""}
        </div>
      </div>
    `;
  }

  _renderCurrent(data) {
    const current = data.weather?.current;
    if (!current) return '<div class="section">No current data</div>';

    const info = this._getWeatherInfo(current.weather_code);
    const unitLabel = current.temperature_2m != null ? "" : "";

    return `
      <div class="section current-weather">
        <div class="location-name">${data.location?.name || "Primary"}</div>
        <div class="current-main">
          <span class="weather-emoji">${info.emoji}</span>
          <span class="current-temp">${this._formatTemp(current.temperature_2m)}</span>
          <div class="current-details">
            <div class="weather-desc">${info.desc}</div>
            <div class="detail-row">Feels like ${this._formatTemp(current.apparent_temperature)}</div>
            <div class="detail-row">Humidity ${current.relative_humidity_2m ?? "--"}%</div>
            <div class="detail-row">Wind ${Math.round(current.wind_speed_10m ?? 0)} mph</div>
          </div>
        </div>
      </div>
    `;
  }

  _renderHourly(data) {
    const hourly = data.weather?.hourly;
    if (!hourly || !hourly.time) return "";

    // Show next 24 hours
    const hours = hourly.time.slice(0, 24).map((t, i) => ({
      time: t,
      temp: hourly.temperature_2m?.[i],
      code: hourly.weather_code?.[i],
      precip: hourly.precipitation_probability?.[i],
    }));

    return `
      <div class="section hourly-section">
        <div class="section-title">Hourly Forecast</div>
        <div class="hourly-scroll">
          ${hours
            .map((h) => {
              const info = this._getWeatherInfo(h.code);
              return `
              <div class="hourly-item">
                <div class="hour-label">${this._formatHour(h.time)}</div>
                <div class="hour-emoji">${info.emoji}</div>
                <div class="hour-temp">${this._formatTemp(h.temp)}</div>
                ${h.precip != null && h.precip > 0 ? `<div class="hour-precip">${h.precip}%</div>` : ""}
              </div>
            `;
            })
            .join("")}
        </div>
      </div>
    `;
  }

  _renderDaily(data) {
    const daily = data.weather?.daily;
    if (!daily || !daily.time) return "";

    const days = daily.time.map((t, i) => ({
      date: t,
      code: daily.weather_code?.[i],
      high: daily.temperature_2m_max?.[i],
      low: daily.temperature_2m_min?.[i],
      precip: daily.precipitation_probability_max?.[i],
    }));

    return `
      <div class="section">
        <div class="section-title">10-Day Forecast</div>
        <div class="daily-list">
          ${days
            .map((d, i) => {
              const info = this._getWeatherInfo(d.code);
              const dayLabel = i === 0 ? "Today" : this._formatDay(d.date);
              return `
              <div class="daily-row">
                <span class="day-label">${dayLabel}</span>
                <span class="day-emoji">${info.emoji}</span>
                <span class="day-precip">${d.precip != null && d.precip > 0 ? d.precip + "%" : ""}</span>
                <span class="day-low">${this._formatTemp(d.low)}</span>
                <span class="day-bar"></span>
                <span class="day-high">${this._formatTemp(d.high)}</span>
              </div>
            `;
            })
            .join("")}
        </div>
      </div>
    `;
  }

  _renderAdditional(locations) {
    return `
      <div class="section">
        <div class="section-title">Other Locations</div>
        <div class="additional-list">
          ${locations
            .map((loc) => {
              const current = loc.weather?.current;
              if (!current) return "";
              const info = this._getWeatherInfo(current.weather_code);
              return `
              <div class="additional-row">
                <span class="add-name">${loc.location?.name || "?"}</span>
                <span class="add-emoji">${info.emoji}</span>
                <span class="add-temp">${this._formatTemp(current.temperature_2m)}</span>
                <span class="add-desc">${info.desc}</span>
              </div>
            `;
            })
            .join("")}
        </div>
      </div>
    `;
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

      .weather-container {
        padding: 16px;
        display: flex;
        flex-direction: column;
        gap: 16px;
      }

      .top-row {
        display: flex;
        gap: 16px;
        align-items: stretch;
      }

      .top-row > .current-weather {
        flex-shrink: 0;
      }

      .top-row > .section:last-child {
        flex: 1;
        min-width: 0;
      }

      .bottom-row {
        display: flex;
        gap: 16px;
        align-items: flex-start;
      }

      .bottom-row > .section:first-child {
        flex: 1;
        min-width: 0;
      }

      .bottom-row > .section:last-child {
        flex-shrink: 0;
      }

      .loading, .error {
        display: flex;
        flex-direction: column;
        align-items: center;
        justify-content: center;
        height: 100%;
        color: var(--wb-text-muted, #8899aa);
        font-size: 16px;
        gap: 12px;
      }

      .error-detail { font-size: 13px; opacity: 0.7; }

      .retry-btn {
        padding: 8px 20px;
        border: 1px solid var(--wb-border, #2d3d52);
        border-radius: 6px;
        background: var(--wb-surface-raised, #243044);
        color: var(--wb-text, #e2e8f0);
        cursor: pointer;
        font-size: 14px;
        min-height: 44px;
      }

      .section {
        background: var(--wb-surface, #1a2332);
        border-radius: 10px;
        padding: 14px;
      }

      .section-title {
        font-size: 13px;
        font-weight: 600;
        text-transform: uppercase;
        letter-spacing: 0.5px;
        color: var(--wb-text-muted, #8899aa);
        margin-bottom: 10px;
      }

      /* Current weather */
      .location-name {
        font-size: 15px;
        font-weight: 500;
        color: var(--wb-text-muted, #8899aa);
        margin-bottom: 8px;
      }

      .current-main {
        display: flex;
        align-items: center;
        gap: 16px;
      }

      .weather-emoji { font-size: 48px; line-height: 1; }
      .current-temp {
        font-size: 56px;
        font-weight: 300;
        line-height: 1;
      }

      .current-details {
        display: flex;
        flex-direction: column;
        gap: 2px;
        font-size: 14px;
      }

      .weather-desc {
        font-weight: 600;
        font-size: 16px;
        margin-bottom: 2px;
      }

      .detail-row { color: var(--wb-text-muted, #8899aa); }

      /* Hourly */
      .hourly-section {
        display: flex;
        flex-direction: column;
        overflow: hidden;
      }

      .hourly-scroll {
        display: flex;
        gap: 4px;
        overflow-x: auto;
        padding-bottom: 4px;
        scrollbar-width: thin;
      }

      .hourly-item {
        display: flex;
        flex-direction: column;
        align-items: center;
        gap: 4px;
        min-width: 52px;
        padding: 6px 4px;
        border-radius: 8px;
        font-size: 13px;
      }

      .hourly-item:first-child {
        background: var(--wb-surface-raised, #243044);
      }

      .hour-label { color: var(--wb-text-muted, #8899aa); font-size: 12px; }
      .hour-emoji { font-size: 20px; }
      .hour-temp { font-weight: 600; }
      .hour-precip { color: var(--wb-accent, #60a5fa); font-size: 11px; }

      /* Daily */
      .daily-list { display: flex; flex-direction: column; gap: 6px; }

      .daily-row {
        display: grid;
        grid-template-columns: 60px 30px 40px 40px 1fr 40px;
        align-items: center;
        padding: 4px 0;
        font-size: 14px;
      }

      .day-label { font-weight: 500; }
      .day-emoji { font-size: 18px; text-align: center; }
      .day-precip { color: var(--wb-accent, #60a5fa); font-size: 12px; text-align: right; }
      .day-low { color: var(--wb-text-muted, #8899aa); text-align: right; }
      .day-bar {
        height: 4px;
        border-radius: 2px;
        background: linear-gradient(to right, var(--wb-accent, #60a5fa), var(--wb-warning, #fbbf24));
        margin: 0 8px;
      }
      .day-high { font-weight: 600; }

      /* Additional locations */
      .additional-list { display: flex; flex-direction: column; gap: 8px; }

      .additional-row {
        display: flex;
        align-items: center;
        gap: 8px;
        padding: 8px;
        background: var(--wb-surface-raised, #243044);
        border-radius: 8px;
        font-size: 14px;
        white-space: nowrap;
      }

      .add-name { font-weight: 500; }
      .add-emoji { font-size: 18px; }
      .add-temp { font-weight: 600; margin-left: auto; }
      .add-desc { color: var(--wb-text-muted, #8899aa); display: none; }
    `;
  }
}

customElements.define("weather-panel", WeatherPanel);

/**
 * Map panel web component.
 * Displays a map of the local area showing traffic conditions.
 * Uses Google Maps JavaScript API with TrafficLayer when an API key is
 * configured, otherwise falls back to an OpenStreetMap iframe.
 */

/** Shared promise so the Google Maps script is loaded at most once. */
let _mapsApiPromise = null;

/**
 * Loads the Google Maps JavaScript API, returning a promise that resolves
 * once the API is ready. Subsequent calls return the same promise.
 */
function loadGoogleMapsApi(apiKey) {
  if (_mapsApiPromise) return _mapsApiPromise;

  _mapsApiPromise = new Promise((resolve, reject) => {
    if (window.google?.maps) {
      resolve();
      return;
    }

    const script = document.createElement("script");
    script.src =
      `https://maps.googleapis.com/maps/api/js` +
      `?key=${encodeURIComponent(apiKey)}`;
    script.async = true;
    script.defer = true;
    script.onload = () => resolve();
    script.onerror = () => {
      _mapsApiPromise = null;
      reject(new Error("Failed to load Google Maps JavaScript API"));
    };
    document.head.appendChild(script);
  });

  return _mapsApiPromise;
}

class MapPanel extends HTMLElement {
  constructor() {
    super();
    this.attachShadow({ mode: "open" });
  }

  connectedCallback() {
    this._render();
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
    const settings = this.settings;
    const lat = settings.global?.location?.latitude ?? 47.6062;
    const lng = settings.global?.location?.longitude ?? -122.3321;
    const zoom = settings.map?.zoom ?? 10;
    const apiKey = settings.map?.google_maps_api_key;

    this.shadowRoot.innerHTML = `
      <style>
        :host {
          display: block;
          width: 100%;
          height: 100%;
          position: relative;
          background: var(--wb-surface, #1a2332);
        }

        .map-container {
          width: 100%;
          height: 100%;
        }

        .map-frame {
          width: 100%;
          height: 100%;
          border: none;
        }

        .map-error {
          display: flex;
          align-items: center;
          justify-content: center;
          width: 100%;
          height: 100%;
          color: var(--wb-text-muted, #8899aa);
          font-size: 14px;
          padding: 24px;
          text-align: center;
        }

        .api-key-notice {
          position: absolute;
          bottom: 12px;
          left: 12px;
          right: 12px;
          display: flex;
          align-items: center;
          gap: 8px;
          padding: 10px 14px;
          background: rgba(15, 23, 36, 0.9);
          border: 1px solid var(--wb-border, #2d3d52);
          border-radius: 8px;
          font-size: 13px;
          color: var(--wb-text-muted, #8899aa);
        }

        .api-key-notice code {
          color: var(--wb-accent, #60a5fa);
          background: var(--wb-surface-raised, #243044);
          padding: 2px 6px;
          border-radius: 4px;
          font-size: 12px;
        }
      </style>
    `;

    if (apiKey) {
      this._renderGoogleMap(apiKey, lat, lng, zoom);
    } else {
      this._renderOpenStreetMap(lat, lng);
    }
  }

  /** Initialize Google Maps JavaScript API with TrafficLayer. */
  _renderGoogleMap(apiKey, lat, lng, zoom) {
    const container = document.createElement("div");
    container.className = "map-container";
    this.shadowRoot.appendChild(container);

    loadGoogleMapsApi(apiKey)
      .then(() => {
        const map = new google.maps.Map(container, {
          center: { lat, lng },
          zoom,
          mapTypeId: "roadmap",
          disableDefaultUI: true,
          zoomControl: true,
        });

        const trafficLayer = new google.maps.TrafficLayer();
        trafficLayer.setMap(map);
      })
      .catch(() => {
        container.className = "map-error";
        container.textContent =
          "Failed to load Google Maps. Check your API key and network connection.";
      });
  }

  /** Fallback: render an OpenStreetMap iframe. */
  _renderOpenStreetMap(lat, lng) {
    const osmUrl =
      `https://www.openstreetmap.org/export/embed.html` +
      `?bbox=${lng - 0.5},${lat - 0.3},${lng + 0.5},${lat + 0.3}` +
      `&layer=mapnik` +
      `&marker=${lat},${lng}`;

    const wrapper = document.createElement("div");
    wrapper.innerHTML = `
      <iframe
        class="map-frame"
        src="${osmUrl}"
        allowfullscreen
        loading="lazy">
      </iframe>
      <div class="api-key-notice">
        <sl-icon name="info-circle"></sl-icon>
        Set <code>map.google_maps_api_key</code> in settings.json for Google Maps with traffic overlay
      </div>
    `;

    for (const child of [...wrapper.children]) {
      this.shadowRoot.appendChild(child);
    }
  }
}

customElements.define("map-panel", MapPanel);

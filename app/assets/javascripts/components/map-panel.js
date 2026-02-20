/**
 * Map panel web component.
 * Displays a map of the local area showing traffic conditions.
 * Uses Google Maps embed (iframe) centered on the configured location.
 */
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
    const lat = settings.location?.latitude ?? 47.6062;
    const lng = settings.location?.longitude ?? -122.3321;
    const zoom = settings.map_zoom ?? 10;
    const apiKey = settings.google_maps_api_key;

    let mapContent;

    if (apiKey) {
      // Use Google Maps Embed API with traffic layer
      const embedUrl =
        `https://www.google.com/maps/embed/v1/view` +
        `?key=${encodeURIComponent(apiKey)}` +
        `&center=${lat},${lng}` +
        `&zoom=${zoom}` +
        `&maptype=roadmap`;

      mapContent = `
        <iframe
          class="map-frame"
          src="${embedUrl}"
          allowfullscreen
          loading="lazy"
          referrerpolicy="no-referrer-when-downgrade">
        </iframe>
      `;
    } else {
      // Fallback: OpenStreetMap embed (no API key required)
      const osmUrl =
        `https://www.openstreetmap.org/export/embed.html` +
        `?bbox=${lng - 0.5},${lat - 0.3},${lng + 0.5},${lat + 0.3}` +
        `&layer=mapnik` +
        `&marker=${lat},${lng}`;

      mapContent = `
        <iframe
          class="map-frame"
          src="${osmUrl}"
          allowfullscreen
          loading="lazy">
        </iframe>
        <div class="api-key-notice">
          <sl-icon name="info-circle"></sl-icon>
          Set <code>google_maps_api_key</code> in settings.json for Google Maps with traffic overlay
        </div>
      `;
    }

    this.shadowRoot.innerHTML = `
      <style>
        :host {
          display: block;
          width: 100%;
          height: 100%;
          position: relative;
          background: var(--wb-surface, #1a2332);
        }

        .map-frame {
          width: 100%;
          height: 100%;
          border: none;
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
      ${mapContent}
    `;
  }
}

customElements.define("map-panel", MapPanel);

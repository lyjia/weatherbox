WEATHERBOX is a relatively simple, minimal web application with an interactive frontend, designed to be used on a kiosk or as a mobile app accessed through the local network.

This Ruby on Rails app provides both the backend and frontend for WeatherBox, and it will be deployed on a minimal Debian Linux or similar server, with its backend service deployed via systemd or via Docker.

The frontend is to be built leveraging Web Components. If possible, it should be built using ONLY webcomponents. You may bring in a library of webcomponents such as Shoelace if you wish.

WeatherBox is designed to be a display that is hung up on a wall that displays three things:

* The weather and forecast for the current location (and a few extra locations in a condensed format), including hourly forecasts for the next several hours and daily forecasts for the next week or so. This should be displayed in a visual appealing but compact format. Data should be sourced from freely-available APIs or data sources if possible. The backend should update this data on a regular basis.
* A map of the current location out to 25-50 miles, showing only freeways and major roads, which displays traffic conditions and other relevant information. If we can leverage Google Maps, even if its just leaving a window to maps.google.com centered on our location with the appropriate overlays, that would be best. Even better is if we can get this information displayed through the google maps API.
* A calendar showing upcoming events for today and a condensed view for the next view days. This should connect to my Google Calendar and display events. This should also have a clock to show the current time plus a world clock for other timezones.

There is a tab or menu bar across the top of the screen that allows the user to toggle between the different views. When more than one tab is selected they should tile vertically (if viewed in portrait mode) with spacing appropriate for the screen contents. The user should be able to manually drag the shared borders of the tabs to change their sizing. All of this should be touch-friendly and resolution-independent, though the device it will be used with has a 1080p display and will be mounted in portrait mode. 

User preferences and settings should be stored in the project root in a settings.json file. This file should be created automatically if it does not exist. There should also be documentation describing the format of the file and for each setting in README.md.
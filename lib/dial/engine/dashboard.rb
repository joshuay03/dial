# frozen_string_literal: true

module Dial
  class Dashboard
    class << self
      def html env, headers
        <<~HTML
          <!doctype html>
          <html lang="en">
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1">
              <title>Dial | Profile dashboard</title>
              <style>#{style}</style>
            </head>
            <body>
              <h1>Dial | Profile dashboard</h1>
              <p id="empty">No profiles yet. Visit a profiled page in this browser, then reload the dashboard.</p>
              <div id="profiles" hidden>
                <table>
                  <thead>
                    <tr>
                      <th>Recorded</th>
                      <th>Controller#action</th>
                      <th>Request timing</th>
                      <th>Allocations</th>
                      <th>N+1s</th>
                      <th>Profile</th>
                    </tr>
                  </thead>
                  <tbody></tbody>
                </table>
              </div>
              <script nonce="#{Util.configured_nonce env, headers}">
                #{script}
              </script>
            </body>
          </html>
        HTML
      end

      private

      def style
        <<~CSS
          body {
            max-width: 64rem;
            margin: 2rem auto;
            padding: 0 1rem;
          }

          h1 {
            font-size: 1.5rem;
            border-bottom: 2px solid black;
            padding-bottom: 0.5rem;
          }

          div {
            overflow-x: auto;
          }

          table {
            width: 100%;
            border-collapse: collapse;
            text-align: left;
            white-space: nowrap;
            font-variant-numeric: tabular-nums;
          }

          th, td {
            padding: 0.65rem;
            border-bottom: 1px solid #ddd;
          }

          thead, tbody tr:hover {
            background-color: #f5f5f5;
          }
        CSS
      end

      def script
        <<~JS
          var empty = document.getElementById("empty");
          var profiles = document.getElementById("profiles");
          var path = location.pathname.replace(/\\/$/, "");
          var recorded = new Intl.DateTimeFormat(undefined, {
            year: "numeric", month: "short", day: "numeric",
            hour: "numeric", minute: "numeric", second: "numeric", fractionalSecondDigits: 3
          });

          function loadProfiles() {
            try {
              var items = JSON.parse(localStorage.getItem("dial_profiles:" + path) || "[]");
              return items.filter(item => item.expiresAt > Date.now());
            } catch (e) {
              empty.textContent = "Could not read profiles from browser storage.";
              return [];
            }
          }

          function addProfile(profile) {
            var row = profiles.querySelector("tbody").insertRow();
            row.insertCell().textContent = recorded.format(profile.time);
            row.insertCell().textContent = profile.route;
            row.insertCell().textContent = profile.timing + "ms";
            row.insertCell().textContent = profile.allocations.toLocaleString();
            row.insertCell().textContent = profile.nPlusOnes;

            var url = new URL("profile", location.origin + path);
            url.searchParams.set("key", profile.key);
            var link = document.createElement("a");
            link.href = "#{VERNIER_VIEWER_URL}/from-url/" + encodeURIComponent(url.href);
            link.target = "_blank";
            link.textContent = "View profile";
            row.insertCell().append(link);
          }

          var historyItems = loadProfiles();
          if (historyItems.length) {
            empty.hidden = true;
            profiles.hidden = false;
            historyItems.forEach(addProfile);
          }
        JS
      end
    end
  end
end

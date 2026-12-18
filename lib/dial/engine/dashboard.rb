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
              <p id="hint" role="status" hidden></p>
              <div id="comparison" hidden>
                <table>
                  <thead>
                    <tr>
                      <th>Metric</th>
                      <th>Baseline</th>
                      <th>Comparison</th>
                      <th>Change</th>
                    </tr>
                  </thead>
                  <tbody></tbody>
                </table>
                <p><a target="_blank">Compare in Firefox Profiler</a></p>
              </div>
              <div id="profiles" hidden>
                <table>
                  <thead>
                    <tr>
                      <th>Compare</th>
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
            margin-bottom: 1.5rem;
          }

          tr:has(:checked) {
            background-color: #eef5ff;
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
          var hint = document.getElementById("hint");
          var comparison = document.getElementById("comparison");
          var selected = [];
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

          function profileUrl(profile) {
            var url = new URL("profile", location.origin + path);
            url.searchParams.set("key", profile.key);
            return "#{VERNIER_VIEWER_URL}/from-url/" + encodeURIComponent(url.href);
          }

          function addProfile(profile) {
            var row = profiles.querySelector("tbody").insertRow();
            var checkbox = document.createElement("input");
            checkbox.type = "checkbox";
            checkbox.setAttribute("aria-label", "Compare " + profile.route + " at " + recorded.format(profile.time));
            checkbox.addEventListener("change", () => {
              if (checkbox.checked) {
                selected.push(profile);
              } else {
                selected = selected.filter(item => item !== profile);
              }
              updateComparison();
            });
            row.insertCell().append(checkbox);
            row.insertCell().textContent = recorded.format(profile.time);
            row.insertCell().textContent = profile.route;
            row.insertCell().textContent = profile.timing + "ms";
            row.insertCell().textContent = profile.allocations.toLocaleString();
            row.insertCell().textContent = profile.nPlusOnes;

            var link = document.createElement("a");
            link.href = profileUrl(profile);
            link.target = "_blank";
            link.textContent = "View profile";
            row.insertCell().append(link);
          }

          function updateComparison() {
            profiles.querySelectorAll("input").forEach(input => {
              input.disabled = historyItems.length < 2 || (selected.length === 2 && !input.checked);
            });

            comparison.hidden = selected.length !== 2;
            if (historyItems.length < 2) {
              hint.textContent = "Record another profile to compare requests.";
            } else if (!selected.length) {
              hint.textContent = "Select two profiles to compare. The first is the baseline.";
            } else if (selected.length === 1) {
              hint.textContent = "Select a second profile to compare with the baseline.";
            } else {
              hint.textContent = "Uncheck either profile to change the comparison.";
              compareProfiles(selected[0], selected[1]);
              comparison.scrollIntoView({ block: "nearest" });
            }
          }

          function compareProfiles(baseline, comparisonProfile) {
            var body = comparison.querySelector("tbody");
            body.replaceChildren();

            function addRow(label, before, after, change = "") {
              var row = body.insertRow();
              [label, before, after, change].forEach(value => row.insertCell().textContent = value);
            }

            function addMetric(label, before, after, unit = "") {
              function format(value, signed = false) {
                if (value == null) return "N/A";
                return value.toLocaleString(undefined, { signDisplay: signed ? "exceptZero" : "auto" }) + unit;
              }

              var change = before == null || after == null ? null : after - before;
              addRow(label, format(before), format(after), format(change, true));
            }

            addRow("Recorded", recorded.format(baseline.time), recorded.format(comparisonProfile.time));
            addRow("Controller#action", baseline.route, comparisonProfile.route);
            addMetric("Request timing", baseline.timing, comparisonProfile.timing, "ms");
            addMetric("Allocations", baseline.allocations, comparisonProfile.allocations);
            addMetric("N+1s", baseline.nPlusOnes, comparisonProfile.nPlusOnes);
            addMetric("GC count", baseline.collections, comparisonProfile.collections);

            var before = baseline.serverTiming || {};
            var after = comparisonProfile.serverTiming || {};
            var events = new Set([...Object.keys(before), ...Object.keys(after)]);
            events.forEach(event => addMetric(event, before[event], after[event], "ms"));

            var link = comparison.querySelector("a");
            link.hidden = baseline.thread == null || comparisonProfile.thread == null;
            if (link.hidden) return;

            var url = new URL("#{VERNIER_VIEWER_URL}/compare/calltree/");
            [baseline, comparisonProfile].forEach(profile => {
              url.searchParams.append("profiles[]", profileUrl(profile) + "/calltree/?thread=" + profile.thread);
            });
            // The third thread is the diff between the two selected threads.
            url.searchParams.set("thread", "2");
            link.href = url.href;
          }

          var historyItems = loadProfiles();
          if (historyItems.length) {
            empty.hidden = true;
            profiles.hidden = false;
            hint.hidden = false;
            historyItems.forEach(addProfile);
            updateComparison();
          }
        JS
      end
    end
  end
end

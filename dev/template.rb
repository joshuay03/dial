# frozen_string_literal: true

gem "dial", path: "/dial"

route <<~RUBY
  mount Dial::Engine, at: "/dial"
  root "gauges#index"
RUBY

after_bundle do
  generate :scaffold, "Gauge name:string"
  generate :model, "Indicator gauge:references value:integer"

  inject_into_class "app/models/gauge.rb", "Gauge", "  has_many :indicators, dependent: :destroy\n"

  inject_into_file "app/controllers/gauges_controller.rb", after: "@gauges = Gauge.all\n" do
    "    @gauges = @gauges.includes :indicators if params[:eager_load]\n"
  end

  prepend_to_file "app/views/gauges/index.html.erb", <<~ERB
    <%= link_to "With N+1 queries", gauges_path %> |
    <%= link_to "With eager loading", eager_load: true %>
  ERB

  append_to_file "app/views/gauges/_gauge.html.erb", <<~ERB
    <p><strong>Indicators:</strong> <%= gauge.indicators.map(&:value).join ", " %></p>
  ERB

  append_to_file "db/seeds.rb", <<~'RUBY'
    10.times do |i|
      gauge = Gauge.create! name: "Gauge #{i + 1}"
      5.times { gauge.indicators.create! value: rand(100) }
    end
  RUBY
end

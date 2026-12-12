# Pin npm packages by running ./bin/importmap

# V1 informational pages use Turbo alone. Event pages and V2 load the controllers too.
pin "application", preload: "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js", preload: "application"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js", preload: "application"
pin_all_from "app/javascript/controllers", under: "controllers", preload: "application"

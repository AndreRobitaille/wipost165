# Pin npm packages by running ./bin/importmap

# Event pages and V2 load the controllers. History imports its reader
# after the import map is in place.
pin "application", preload: "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "post_history", preload: false
pin "history_share", preload: false
pin "history_reader", preload: false
pin "history_collection", preload: false
pin "@hotwired/stimulus", to: "stimulus.min.js", preload: "application"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js", preload: "application"
pin_all_from "app/javascript/controllers", under: "controllers", preload: "application"

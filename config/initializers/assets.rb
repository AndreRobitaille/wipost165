# Be sure to restart your server when you modify this file.

# Version of your assets, change this if you want to expire all your assets.
Rails.application.config.assets.version = "1.0"

# Local production builds use public/assets, including the manifest that ships
# in the image. Keep that manifest from masking edits in development or test.
if Rails.env.development? || Rails.env.test?
  Rails.application.config.assets.output_path = Rails.root.join("tmp/assets", Rails.env)
end

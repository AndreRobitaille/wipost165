# Run with ruby script/build_why_images.rb and ImageMagick 7 when either source changes.
require "pathname"

images = Pathname.new(__dir__).parent.join("app/assets/images")

[ 480, 864, 1200 ].each do |width|
  system("magick", images.join("pull-up-a-chair.webp").to_s, "-resize", "#{width}x",
    "-strip", "-quality", "86", "-define", "webp:method=6",
    images.join("pull-up-a-chair-#{width}.webp").to_s, exception: true)
end

# The emblem never exceeds 112 CSS pixels. Preserve its outline and transparent
# background, and encode each proportional resize losslessly.
[ 112, 224, 336 ].each do |width|
  system("magick", images.join("legion-emblem.png").to_s, "-resize", "#{width}x",
    "-strip", "-define", "webp:lossless=true",
    images.join("legion-emblem-#{width}.webp").to_s, exception: true)
end

namespace :history do
  desc "Prepare sharing JPEGs from the public History originals and headlines"
  task previews: :environment do
    program = system("magick", "-version", out: File::NULL) ? "magick" : "convert"
    HistoryPreview.all.each do |preview|
      output = Rails.public_path.join(preview.path.delete_prefix("/"))
      next if output.size?

      output.dirname.mkpath
      if preview.source
        original = Rails.root.join("app/assets/images", preview.source.image)
        crop = []
        if preview.crop.any?
          x, y, width, height = preview.crop
          crop = [ "-crop", "#{width}x#{height}+#{x}+#{y}", "+repage" ]
        end
        args = [ original.to_s, *crop, "-thumbnail", "1200x630" ]
      else
        # A picture from a different occasion could imply it depicts this event.
        font = Rails.root.join("app/assets/fonts/body-bold.woff")
        args = [ "-font", font.to_s, "-background", "#122a40", "-gravity", "center",
          "(", "-fill", "#ffd577", "-pointsize", "40", "label:Post 165  ·  Two Rivers", ")",
          "(", "-size", "1060x40", "xc:#122a40", ")",
          "(", "-size", "1060x", "-fill", "white", "-pointsize", "68", "caption:#{preview.headline}",
            "-resize", "1060x408>", ")", "-append" ]
      end
      system(program, *args, "-gravity", "center",
        "-background", "#122a40", "-extent", "1200x630", "-strip", "-quality", "86", output.to_s, exception: true)
    end
  end
end

Rake::Task["assets:precompile"].enhance do
  Rake::Task["history:previews"].invoke
end

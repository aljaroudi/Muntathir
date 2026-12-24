require "tmpdir"
require_relative "../ios/support"

source = File.join(__dir__, "Muntathir-1024.png")
run = MuntathirRelease.method(:run!)
raise "Expected a 1024px master icon" unless run.call("magick", "identify", "-format", "%wx%h", source) == "1024x1024"

# Exclude the glossy border, then separate the ivory and gold from the emerald
# using the red channel. The alpha doubles as Android's themed icon mask.
# Place the 72dp visible area in a 108dp adaptive canvas at xxxhdpi.
foreground = "src/main/res/drawable-xxxhdpi/ic_launcher_foreground.png"
phone = File.expand_path("../../android/app/#{foreground}", __dir__)
run.call("magick", source, "-gravity", "center", "-crop", "614x768+0+0", "+repage",
         "(", "+clone", "-channel", "R", "-separate", "+channel", "-threshold", "48%", ")",
         "-compose", "CopyOpacity", "-composite", "-compose", "over",
         "-background", "none", "-extent", "1536x1536", "-resize", "432x432", "-strip", "PNG32:#{phone}")
# A centered mark must fit inside the 66dp safe circle.
width, height = run.call("magick", phone, "-trim", "-format", "%w %h", "info:").split.map(&:to_i)
raise "Check adaptive icon mask" unless width.positive? && height.positive? && Math.hypot(width, height) <= 66 * 4

[foreground, "src/main/res/drawable/ic_launcher_background.xml"].each do |asset|
  FileUtils.cp(File.expand_path("../../android/app/#{asset}", __dir__),
               File.expand_path("../../android/wear/#{asset}", __dir__))
end

Dir.mktmpdir do |dir|
  icon = File.join(dir, "icon.png")
  run.call("magick", source, "-resize", "512x512", "-strip", "PNG32:#{icon}")
  # The App Store header has no text. Keep the full width and trim below
  # its top-weighted hero to fit Play without distorting the hourglasses.
  header = MuntathirRelease.render_brand_creative!(root: dir, locales: [])
  graphic = File.join(dir, "featureGraphic.png")
  run.call("magick", header, "-resize", "1024x500^", "-gravity", "north", "-extent", "1024x500",
           "-strip", "PNG24:#{graphic}")
  MuntathirRelease::SCREENSHOTS.fetch("playLocales").each_key do |locale|
    images = File.join(__dir__, "metadata", locale, "images")
    FileUtils.mkdir_p(images)
    FileUtils.cp([icon, graphic], images)
  end
end

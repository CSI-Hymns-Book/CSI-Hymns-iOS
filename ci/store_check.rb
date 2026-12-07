# frozen_string_literal: true

# Read-only store check, shared by every app pipeline (CSI Hymns Android/iOS, YKC One, SXG Companion).
# Lists the build numbers Google Play and App Store Connect have already received, so Jenkins can pick
# the next free one and stop before a 10-minute build that the store would reject.
# Never uploads, commits or changes anything: the Play edit it opens is deleted again.
#
#   bundle exec ruby store_check.rb --out FILE [--android PACKAGE] [--ios BUNDLE_ID] [--version X.Y.Z]
#
# Env: PLAY_JSON_KEY (Play service account JSON), ASC_API_KEY (App Store Connect API key JSON in
# fastlane format: key_id, issuer_id, key). A store whose key is missing or has no access is reported
# as not checked; the script itself only fails on bad arguments.
#
# Writes KEY=value lines to FILE:
#   PLAY_CHECKED, PLAY_USED (comma list), PLAY_MAX, PLAY_LANGUAGE, PLAY_NOTE
#   ASC_CHECKED, ASC_MAX, ASC_VERSION_USED (comma list, builds of --version), ASC_LIVE_VERSION, ASC_NOTE

require "json"
require "optparse"

ASC_BUILD_LIMIT = 200

def check_play(package)
  key_path = ENV.fetch("PLAY_JSON_KEY", "")
  return { "PLAY_CHECKED" => "false", "PLAY_NOTE" => "no Play key" } unless File.file?(key_path)

  require "google/apis/androidpublisher_v3"
  require "googleauth"
  service = Google::Apis::AndroidpublisherV3::AndroidPublisherService.new
  service.authorization = Google::Auth::ServiceAccountCredentials.make_creds(
    json_key_io: File.open(key_path), scope: Google::Apis::AndroidpublisherV3::AUTH_ANDROIDPUBLISHER
  )
  edit = service.insert_edit(package)
  begin
    bundles = (service.list_edit_bundles(package, edit.id).bundles || []).map(&:version_code)
    apks = (service.list_edit_apks(package, edit.id).apks || []).map(&:version_code)
    language = service.get_edit_detail(package, edit.id).default_language.to_s
  ensure
    begin
      service.delete_edit(package, edit.id)
    rescue Google::Apis::Error
      nil # uncommitted edits expire on their own
    end
  end
  used = (bundles + apks).compact.map(&:to_i).uniq.sort
  { "PLAY_CHECKED" => "true", "PLAY_USED" => used.join(","), "PLAY_MAX" => used.max.to_i.to_s,
    "PLAY_LANGUAGE" => language, "PLAY_NOTE" => "" }
rescue StandardError => e
  { "PLAY_CHECKED" => "false", "PLAY_NOTE" => "Play not readable: #{e.message.lines.first.to_s.strip[0, 160]}" }
end

def check_app_store(bundle_id, version)
  key_path = ENV.fetch("ASC_API_KEY", "")
  return { "ASC_CHECKED" => "false", "ASC_NOTE" => "no App Store Connect API key" } unless File.file?(key_path)

  require "spaceship"
  Spaceship::ConnectAPI.token = Spaceship::ConnectAPI::Token.from_json_file(key_path)
  app = Spaceship::ConnectAPI::App.find(bundle_id)
  return { "ASC_CHECKED" => "false", "ASC_NOTE" => "#{bundle_id} not found in App Store Connect" } if app.nil?

  builds = Spaceship::ConnectAPI::Build.all(app_id: app.id, limit: ASC_BUILD_LIMIT)
  numbers = builds.map { |b| b.version.to_s }
  for_version = builds.select { |b| b.app_version.to_s == version.to_s }.map { |b| b.version.to_s }
  live = app.get_live_app_store_version
  { "ASC_CHECKED" => "true", "ASC_MAX" => numbers.map(&:to_i).max.to_i.to_s,
    "ASC_VERSION_USED" => for_version.uniq.join(","), "ASC_LIVE_VERSION" => live&.version_string.to_s,
    "ASC_NOTE" => "" }
rescue StandardError => e
  { "ASC_CHECKED" => "false", "ASC_NOTE" => "App Store Connect not readable: #{e.message.lines.first.to_s.strip[0, 160]}" }
end

options = {}
OptionParser.new do |opts|
  opts.on("--out FILE") { |v| options[:out] = v }
  opts.on("--android PACKAGE") { |v| options[:android] = v }
  opts.on("--ios BUNDLE_ID") { |v| options[:ios] = v }
  opts.on("--version VERSION") { |v| options[:version] = v }
end.parse!
abort("store_check.rb: --out is required") unless options[:out]
abort("store_check.rb: give --android and/or --ios") unless options[:android] || options[:ios]

result = {}
result.merge!(check_play(options[:android])) if options[:android]
result.merge!(check_app_store(options[:ios], options[:version])) if options[:ios]

# One line per key; values never contain newlines (notes are cut to their first line).
File.write(options[:out], result.map { |k, v| "#{k}=#{v.to_s.tr("\n", ' ')}" }.join("\n") + "\n")
result.each { |k, v| puts "#{k}=#{v}" }

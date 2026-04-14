require "vcr"

VCR.configure do |config|
  config.cassette_library_dir = "spec/cassettes"
  config.hook_into :webmock
  config.configure_rspec_metadata!

  # Scrub real credentials from recorded cassettes
  config.filter_sensitive_data("<GROQ_API_KEY>") { ENV["GROQ_API_KEY"] }
  config.filter_sensitive_data("<SPOTIFY_CLIENT_ID>") { ENV["SPOTIFY_CLIENT_ID"] }
  config.filter_sensitive_data("<SPOTIFY_CLIENT_SECRET>") { ENV["SPOTIFY_CLIENT_SECRET"] }
end

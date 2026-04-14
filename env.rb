# frozen_string_literal: true

# Load local credential overrides (not committed to git)
overrides = File.expand_path(".env-overrides.rb", __dir__)
require overrides if File.exist?(overrides)

ENV["RAILS_ENV"] ||= "development"

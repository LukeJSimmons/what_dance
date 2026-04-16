# Fetches time-signature context for a song from Tavily's web search API.
#
# For songs the AI has no direct training data on, injecting real search
# results (from chord sites, music databases, Wikipedia, etc.) into the
# prompt gives it the factual grounding it needs rather than guessing from
# genre alone.
#
# Returns an array of short text snippets (up to MAX_SNIPPETS), or an empty
# array if the search fails or the API key is absent.
class SongResearchService
  TAVILY_URL   = "https://api.tavily.com/search"
  MAX_SNIPPETS = 3
  SNIPPET_MAX_CHARS = 300

  def initialize(song:)
    @song = song
    @conn = Faraday.new do |f|
      f.response :raise_error
    end
  end

  def call
    return [] unless api_key.present?

    response = @conn.post(TAVILY_URL) do |req|
      req.headers["Content-Type"] = "application/json"
      req.body = {
        api_key: api_key,
        query: search_query,
        search_depth: "basic",
        max_results: MAX_SNIPPETS,
        include_answer: false
      }.to_json
    end

    results = JSON.parse(response.body)["results"] || []
    snippets = results.filter_map { |r| r["content"].presence }
                      .map { |s| s.strip.truncate(SNIPPET_MAX_CHARS) }

    Rails.logger.info "Song research for \"#{@song.title}\": #{snippets.size} snippet(s) found"
    snippets
  rescue StandardError => e
    Rails.logger.warn "Song research failed for \"#{@song.title}\": #{e.message}"
    []
  end

  private

  def search_query
    # Target music-theory and chord-chart sites that typically include time
    # signature and BPM in their content. Quoting the title avoids loose matches.
    %("#{@song.title}" #{@song.artist} time signature BPM tempo beats per minute)
  end

  def api_key
    ENV["TAVILY_API_KEY"]
  end
end

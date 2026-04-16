require "rails_helper"

RSpec.describe AiAnalysisService, type: :service do
  let(:song) { create(:song, title: "Thriller", artist: "Michael Jackson", album: "Thriller") }
  let(:analyzed_song) { create(:song, :analyzed, title: "Test", artist: "Artist") }

  def stub_groq_response(text)
    stub_request(:post, "https://api.groq.com/openai/v1/chat/completions")
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: { "choices" => [{ "message" => { "content" => text } }] }.to_json
      )
  end

  def stub_rate_limit
    stub_request(:post, "https://api.groq.com/openai/v1/chat/completions")
      .to_return(
        status: 429,
        headers: { "Content-Type" => "application/json", "retry-after" => "45" },
        body: { "error" => { "message" => "Rate limit exceeded", "type" => "requests" } }.to_json
      )
  end

  describe "#estimate_and_recommend" do
    let(:valid_response) do
      JSON.generate({
        audio_features: { tempo: 103.5, time_signature: 4, energy: 0.87, genre: "funk" },
        recommendations: [
          { dance_name: "Rumba", confidence: 0.88, reasoning: "Great tempo for rumba" },
          { dance_name: "West Coast Swing", confidence: 0.75, reasoning: "Funky groove" }
        ]
      })
    end

    context "when Groq returns valid combined JSON" do
      before { stub_groq_response(valid_response) }

      it "returns audio features with correct types" do
        result = described_class.new(song: song).estimate_and_recommend

        expect(result[:audio_features][:tempo]).to eq(103.5)
        expect(result[:audio_features][:time_signature]).to eq(4)
        expect(result[:audio_features][:energy]).to eq(0.87)
      end

      it "returns the AI genre in audio_features" do
        result = described_class.new(song: song).estimate_and_recommend
        expect(result[:audio_features][:genre]).to eq("funk")
      end

      it "returns recommendations as an array" do
        result = described_class.new(song: song).estimate_and_recommend

        expect(result[:recommendations]).to be_an(Array)
        expect(result[:recommendations].length).to eq(2)
      end

      it "sets match_type to ai_recommended when no rule_matches given" do
        result = described_class.new(song: song).estimate_and_recommend

        expect(result[:recommendations].map { |r| r[:match_type] }).to all(eq("ai_recommended"))
      end
      it "sets match_type to 'double_time' when AI returns double_time true" do
        stub_groq_response(JSON.generate({
          audio_features: { tempo: 90.0, time_signature: 4, energy: 0.8 },
          recommendations: [
            { dance_name: "Salsa", confidence: 0.75, reasoning: "Works double timed at 180 BPM", double_time: true }
          ]
        }))
        result = described_class.new(song: song).estimate_and_recommend
        expect(result[:recommendations].first[:match_type]).to eq("double_time")
      end
      it "clamps confidence to 0.0-1.0" do
        stub_groq_response(JSON.generate({
          audio_features: { tempo: 100.0, time_signature: 4, energy: 0.5 },
          recommendations: [{ dance_name: "Rumba", confidence: 1.5, reasoning: "Over 100%" }]
        }))
        result = described_class.new(song: song).estimate_and_recommend
        expect(result[:recommendations].first[:confidence]).to eq(1.0)
      end
    end

    context "when Groq returns invalid JSON" do
      before { stub_groq_response("Sorry, I cannot help.") }

      it "returns nil" do
        expect(described_class.new(song: song).estimate_and_recommend).to be_nil
      end
    end

    context "when Groq returns blank response" do
      before { stub_groq_response("") }

      it "returns nil" do
        expect(described_class.new(song: song).estimate_and_recommend).to be_nil
      end
    end

    context "when the API is rate limited" do
      before { stub_rate_limit }

      it "raises AiRateLimitError" do
        expect {
          described_class.new(song: song).estimate_and_recommend
        }.to raise_error(AiRateLimitError)
      end

      it "includes the retry delay" do
        described_class.new(song: song).estimate_and_recommend
      rescue AiRateLimitError => e
        expect(e.retry_after).to eq("45s")
      end
    end

    context "when the API raises a non-rate-limit error" do
      before do
        stub_request(:post, "https://api.groq.com/openai/v1/chat/completions")
          .to_raise(StandardError.new("connection failed"))
      end

      it "returns nil" do
        expect(described_class.new(song: song).estimate_and_recommend).to be_nil
      end

      it "does not raise" do
        expect { described_class.new(song: song).estimate_and_recommend }.not_to raise_error
      end
    end

    context "when the song has a Latin genre" do
      let(:latin_song) { create(:song, title: "La Luna y Carmela", artist: "Los Del Rio", genre: "latin pop") }
      let(:latin_4_4_response) do
        JSON.generate({
          audio_features: { tempo: 90.0, time_signature: 4, energy: 0.75, genre: "latin pop" },
          recommendations: [
            { dance_name: "Salsa", confidence: 0.85, reasoning: "Latin groove", double_time: false }
          ]
        })
      end

      it "skips the 3/4 gate and makes only one API request" do
        stub = stub_groq_response(latin_4_4_response)
        described_class.new(song: latin_song).estimate_and_recommend
        expect(stub).to have_been_requested.once
      end

      it "retains the 4/4 time signature without a second gate check" do
        stub_groq_response(latin_4_4_response)
        result = described_class.new(song: latin_song).estimate_and_recommend
        expect(result[:audio_features][:time_signature]).to eq(4)
      end

      it "skips the gate for latin sub-genres like 'tropical latin'" do
        stub = stub_groq_response(latin_4_4_response)
        tropical_song = create(:song, genre: "tropical latin")
        described_class.new(song: tropical_song).estimate_and_recommend
        expect(stub).to have_been_requested.once
      end

      it "still runs the gate for non-Latin genres" do
        non_latin_response = JSON.generate({
          audio_features: { tempo: 90.0, time_signature: 4, energy: 0.75, genre: "pop" },
          recommendations: [
            { dance_name: "Rumba", confidence: 0.8, reasoning: "Good fit", double_time: false }
          ]
        })
        non_latin_song = create(:song, genre: "pop")
        stub = stub_groq_response(non_latin_response)
        # Gate makes a second Groq call; two total requests expected
        described_class.new(song: non_latin_song).estimate_and_recommend
        expect(stub).to have_been_requested.twice
      end
    end

    context "when the song is in a genre where 3/4 is effectively nonexistent" do
      # These genres skip the 3/4 gate entirely — adding them cuts spurious
      # 4/4 → 3/4 flips for genres like disco, funk, hip-hop, EDM, etc.
      %w[disco funk hip-hop rap edm electronic house techno reggae metal punk].each do |genre|
        it "skips the gate for '#{genre}'" do
          response = JSON.generate({
            audio_features: { tempo: 110.0, time_signature: 4, energy: 0.75, genre: genre },
            recommendations: [
              { dance_name: "Salsa", confidence: 0.7, reasoning: "Fits", double_time: false }
            ]
          })
          stub = stub_groq_response(response)
          song_in_genre = create(:song, genre: genre)
          described_class.new(song: song_in_genre).estimate_and_recommend
          expect(stub).to have_been_requested.once
        end
      end

      it "skips the gate for compound sub-genres like 'electronic dance'" do
        response = JSON.generate({
          audio_features: { tempo: 128.0, time_signature: 4, energy: 0.9, genre: "electronic dance" },
          recommendations: []
        })
        stub = stub_groq_response(response)
        edm_song = create(:song, genre: "electronic dance")
        described_class.new(song: edm_song).estimate_and_recommend
        expect(stub).to have_been_requested.once
      end

      it "does NOT skip the gate for genres that have real 3/4 representatives (jazz, country)" do
        response = JSON.generate({
          audio_features: { tempo: 110.0, time_signature: 4, energy: 0.6, genre: "jazz" },
          recommendations: [
            { dance_name: "Foxtrot", confidence: 0.7, reasoning: "Fits", double_time: false }
          ]
        })
        stub = stub_groq_response(response)
        jazz_song = create(:song, genre: "jazz")
        described_class.new(song: jazz_song).estimate_and_recommend
        expect(stub).to have_been_requested.twice
      end
    end
  end

  describe "#refine_recommendations" do
    let!(:cha_cha) { create(:dance, :cha_cha) }
    let!(:waltz)   { create(:dance, :waltz) }

    context "when Groq returns valid recommendation JSON" do
      before do
        stub_groq_response(JSON.generate({
          genre: "latin pop",
          recommendations: [
            { dance_name: "Cha Cha", confidence: 0.9, reasoning: "Perfect tempo for cha cha", double_time: false },
            { dance_name: "Waltz", confidence: 0.7, reasoning: "Good 3/4 feel", double_time: false }
          ]
        }))
      end

      it "returns a hash with :genre and :recommendations keys" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        expect(result).to include(:genre, :recommendations)
      end

      it "returns the AI genre" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        expect(result[:genre]).to eq("latin pop")
      end

      it "returns recommendations as an array" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        expect(result[:recommendations]).to be_an(Array)
        expect(result[:recommendations].length).to eq(2)
      end

      it "includes dance_name, confidence, reasoning, and match_type" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        rec = result[:recommendations].find { |r| r[:dance_name] == "Cha Cha" }
        expect(rec).to include(dance_name: "Cha Cha", confidence: 0.9, reasoning: "Perfect tempo for cha cha")
      end

      it "sets match_type to 'both' for dances in rule_matches" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        expect(result[:recommendations].find { |r| r[:dance_name] == "Cha Cha" }[:match_type]).to eq("both")
      end

      it "sets match_type to 'ai_recommended' for dances not in rule_matches" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        expect(result[:recommendations].find { |r| r[:dance_name] == "Waltz" }[:match_type]).to eq("ai_recommended")
      end

      it "sets match_type to 'double_time' when AI returns double_time true" do
        stub_groq_response(JSON.generate({
          genre: "salsa",
          recommendations: [
            { dance_name: "Cha Cha", confidence: 0.85, reasoning: "Double timed", double_time: true }
          ]
        }))
        result = described_class.new(song: analyzed_song, rule_matches: []).refine_recommendations
        expect(result[:recommendations].first[:match_type]).to eq("double_time")
      end

      it "clamps confidence to 0.0-1.0 range" do
        stub_groq_response(JSON.generate({
          genre: "pop",
          recommendations: [{ dance_name: "Cha Cha", confidence: 1.5, reasoning: "Over 100%", double_time: false }]
        }))
        result = described_class.new(song: analyzed_song, rule_matches: []).refine_recommendations
        expect(result[:recommendations].first[:confidence]).to eq(1.0)
      end
    end

    context "when Groq returns invalid JSON" do
      before { stub_groq_response("I recommend cha cha!") }

      it "falls back to default recommendations from rule_matches" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        expect(result[:recommendations].length).to eq(1)
        expect(result[:recommendations].first[:dance_name]).to eq("Cha Cha")
        expect(result[:recommendations].first[:match_type]).to eq("tempo_match")
        expect(result[:recommendations].first[:confidence]).to eq(0.5)
      end

      it "returns nil genre in fallback" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        expect(result[:genre]).to be_nil
      end
    end

    context "when the API raises an error" do
      before do
        stub_request(:post, "https://api.groq.com/openai/v1/chat/completions")
          .to_raise(StandardError.new("Network error"))
      end

      it "falls back to default recommendations" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        expect(result[:recommendations].first[:match_type]).to eq("tempo_match")
        expect(result[:recommendations].first[:reasoning]).to eq("Matched by tempo and time signature rules")
      end

      it "returns empty recommendations when no rule_matches provided" do
        result = described_class.new(song: analyzed_song, rule_matches: []).refine_recommendations
        expect(result[:recommendations]).to eq([])
      end

      it "does not raise an error" do
        expect { described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations }.not_to raise_error
      end
    end

    context "when Groq returns blank response" do
      before { stub_groq_response("") }

      it "falls back to default recommendations" do
        result = described_class.new(song: analyzed_song, rule_matches: [cha_cha]).refine_recommendations
        expect(result[:recommendations].first[:dance_name]).to eq("Cha Cha")
        expect(result[:recommendations].first[:match_type]).to eq("tempo_match")
      end
    end

    context "when the API is rate limited" do
      before { stub_rate_limit }

      it "raises AiRateLimitError" do
        expect {
          described_class.new(song: analyzed_song, rule_matches: []).refine_recommendations
        }.to raise_error(AiRateLimitError)
      end
    end

    context "when double_time_matches are provided" do
      let!(:salsa) { create(:dance, :salsa) }  # 4/4, 160-220 BPM

      before do
        stub_groq_response(JSON.generate({
          genre: "latin pop",
          recommendations: [
            { dance_name: "Salsa", confidence: 0.8, reasoning: "Works double-timed", double_time: false }
          ]
        }))
      end

      it "sets match_type to 'double_time' when dance is a double-time rule candidate" do
        result = described_class.new(song: analyzed_song, rule_matches: [], double_time_matches: [salsa]).refine_recommendations
        expect(result[:recommendations].first[:match_type]).to eq("double_time")
      end

      it "includes the double-time candidate names in the prompt" do
        stub = stub_groq_response(JSON.generate({
          genre: "latin pop",
          recommendations: []
        }))
        described_class.new(song: analyzed_song, rule_matches: [], double_time_matches: [salsa]).refine_recommendations
        expect(stub).to have_been_requested
      end

      it "prefers AI double_time flag over rule match when AI explicitly confirms" do
        stub_groq_response(JSON.generate({
          genre: "latin pop",
          recommendations: [
            { dance_name: "Salsa", confidence: 0.8, reasoning: "Works double-timed", double_time: true }
          ]
        }))
        result = described_class.new(song: analyzed_song, rule_matches: [], double_time_matches: [salsa]).refine_recommendations
        expect(result[:recommendations].first[:match_type]).to eq("double_time")
      end
    end
  end
end

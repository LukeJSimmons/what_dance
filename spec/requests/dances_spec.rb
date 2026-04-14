require "rails_helper"

RSpec.describe "Dances", type: :request do
  describe "GET /dances" do
    it "renders the dances index page successfully" do
      get dances_path
      expect(response).to have_http_status(:ok)
    end

    context "with dances in the database" do
      let!(:waltz)   { create(:dance, :waltz) }
      let!(:cha_cha) { create(:dance, :cha_cha) }

      it "renders successfully with dances present" do
        get dances_path
        expect(response).to have_http_status(:ok)
      end

      it "includes dance names in the response body" do
        get dances_path
        expect(response.body).to include("Waltz")
        expect(response.body).to include("Cha Cha")
      end
    end

    context "with no dances in the database" do
      it "renders successfully with no dances" do
        get dances_path
        expect(response).to have_http_status(:ok)
      end
    end
  end

  describe "GET /dances/:id" do
    let!(:dance) { create(:dance, :cha_cha) }

    it "renders the dance page successfully" do
      get dance_path(dance)
      expect(response).to have_http_status(:ok)
    end

    it "includes the dance name in the response" do
      get dance_path(dance)
      expect(response.body).to include("Cha Cha")
    end

    context "with associated analyzed songs" do
      let!(:song) { create(:song, :analyzed) }
      let!(:song_dance) { create(:song_dance, song: song, dance: dance) }

      it "renders the dance page including associated songs" do
        get dance_path(dance)
        expect(response).to have_http_status(:ok)
        expect(response.body).to include(song.title)
      end
    end

    context "when dance does not exist" do
      it "returns a not found response" do
        get dance_path(id: 99999)
        expect(response).to have_http_status(:not_found)
      end
    end
  end
end

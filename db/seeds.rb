dances = [
  { name: "Waltz", categories: ["smooth"], time_signature: "3/4", time_signature_beats: 3, min_tempo: 84, max_tempo: 96, description: "A graceful, flowing dance in 3/4 time with rise and fall movement." },
  { name: "Viennese Waltz", categories: ["smooth"], time_signature: "3/4", time_signature_beats: 3, min_tempo: 150, max_tempo: 180, description: "A fast, elegant rotary dance in 3/4 time." },
  { name: "Tango", categories: ["smooth"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 120, max_tempo: 132, description: "A dramatic, staccato dance with sharp head movements and close hold." },
  { name: "Foxtrot", categories: ["smooth"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 112, max_tempo: 136, description: "A smooth, progressive dance with long, flowing movements." },
  { name: "Quickstep", categories: ["smooth"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 192, max_tempo: 208, description: "A fast, lively dance with hops, skips, and quick footwork." },
  { name: "Cha Cha", categories: ["rhythm", "latin"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 112, max_tempo: 128, description: "A playful, syncopated Latin dance with a distinctive triple step." },
  { name: "Rumba", categories: ["rhythm", "latin"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 96, max_tempo: 144, description: "A slow, sensual Latin dance emphasizing hip movement and connection." },
  { name: "Samba", categories: ["latin"], time_signature: "2/4", time_signature_beats: 2, min_tempo: 96, max_tempo: 104, description: "A lively Brazilian dance with a distinctive bounce action." },
  { name: "Paso Doble", categories: ["latin"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 112, max_tempo: 124, description: "A dramatic dance inspired by the Spanish bullfight." },
  { name: "Jive", categories: ["latin", "swing"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 152, max_tempo: 176, description: "An energetic, bouncy dance with kicks and flicks." },
  { name: "East Coast Swing", categories: ["rhythm", "swing"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 136, max_tempo: 144, description: "A fun, energetic swing dance with a circular motion and rock step." },
  { name: "West Coast Swing", categories: ["swing", "social"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 80, max_tempo: 130, description: "A smooth, versatile swing dance danced in a slot." },
  { name: "Lindy Hop", categories: ["swing", "social"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 120, max_tempo: 180, description: "The original swing dance with aerial moves and improvisation." },
  { name: "Salsa", categories: ["rhythm", "latin", "social"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 160, max_tempo: 220, description: "A lively Latin dance with quick turns and intricate footwork." },
  { name: "Bachata", categories: ["latin", "social"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 108, max_tempo: 152, description: "A sensual Dominican dance with side-to-side movement and hip motion." },
  { name: "Argentine Tango", categories: ["social"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 112, max_tempo: 140, description: "An improvisational, intimate dance with close embrace and complex footwork." },
  { name: "Bolero", categories: ["rhythm"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 96, max_tempo: 104, description: "A slow, romantic dance with controlled, smooth movements and rise and fall." },
  { name: "Mambo", categories: ["rhythm", "latin"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 180, max_tempo: 200, description: "A fast, energetic Latin dance with strong hip action and quick footwork." },
  { name: "Blues", categories: ["social"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 40, max_tempo: 100, description: "A slow, expressive dance emphasizing connection and musicality." },
  { name: "Club Swing", categories: ["swing", "social"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 100, max_tempo: 160, description: "A casual, social swing dance with simple patterns and a relaxed feel." },
  { name: "Hustle", categories: ["rhythm", "social"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 100, max_tempo: 128, description: "A fast, slotted partner dance born in the disco era with quick turns and footwork." }
]

dances.each do |dance_attrs|
  Dance.find_or_create_by!(name: dance_attrs[:name]) do |dance|
    dance.assign_attributes(dance_attrs.except(:name))
  end
end

puts "Created #{Dance.count} dances"

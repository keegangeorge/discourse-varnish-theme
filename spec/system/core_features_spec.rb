# frozen_string_literal: true

RSpec.describe "Core features" do
  before { upload_theme }

  it_behaves_like "having working core features" do
    # Core's topic list assertions expect the standard table, not the split reader.
    before do
      @size = page.current_window.size
      page.current_window.resize_to(1024, @size.last)
    end

    after { page.current_window.resize_to(*@size) if @size }
  end

  context "with split view" do
    fab!(:topics) { Fabricate.times(2, :topic_with_op) }

    it "keeps the topic list open when switching discussions" do
      resize_window(width: 1440) do
        visit("/latest")

        topics.each do |topic|
          within(".vn-browser") { click_link(topic.title) }
          expect(page).to have_css(".topic-post", text: topic.first_post.raw)
          expect(page).to have_css(".vn-row[aria-current]", text: topic.title)
        end
      end
    end
  end
end

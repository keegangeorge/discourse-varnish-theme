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

    it "keeps the Unassigned filter beside the list when opening a topic" do
      skip "Discourse Assign is not loaded" unless SiteSetting.respond_to?(:assign_enabled)

      SiteSetting.assign_enabled = true
      SiteSetting.assigns_public = true
      category = Fabricate(:category, custom_fields: { "enable_unassigned_filter" => "true" })
      topic = Fabricate(:topic_with_op, category:)

      resize_window(width: 1440) do
        visit(category.url)
        filter = ".vn-browser .unassigned a"
        find(filter).click
        expect(page).to have_css("#{filter}[aria-current=page]")
        expect(page).to have_no_css("#navigation-bar .nav-item_unassigned")
        expect(page).to have_no_css(".vn-browser .latest a.active")
        within(".vn-browser") { click_link(topic.title) }
        expect(page).to have_css(".topic-post", text: topic.first_post.raw)
        expect(page).to have_css("#{filter}[aria-current=page]")
      end
    end
  end
end

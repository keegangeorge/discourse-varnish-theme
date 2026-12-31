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

  context "with a searchable category picker" do
    fab!(:admin)
    fab!(:category)

    it "lights the whole search row, not just the input inside it" do
      sign_in(admin)
      PageObjects::Pages::Category.new.visit_general(category)
      find(".category-type-selector").click
      field = find(".d-multi-select__search-input")
      field.hover

      expect(page).to have_css(".d-multi-select__search-container[data-vn-input-glow]")
      expect(field["data-vn-input-glow"]).to be_nil
    end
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

    it "keeps the selected feed when resizing the topic pane" do
      resize_window(width: 1440) do
        visit("/latest")
        expect(page).to have_css(".vn-feeds__links-trigger", text: "Latest")
        find(".vn-browser .vn-resizer").send_keys(:home)
        find(".vn-feeds__links-trigger").click
        find(".vn-feed-menu .hot a").click
        expect(page).to have_current_path("/hot")
        expect(page).to have_no_css(".vn-feed-menu")
        expect(page).to have_no_css("#navigation-bar .nav-item_hot")
        find(".vn-browser .vn-resizer").send_keys(:enter)
        find(".vn-feeds__links-trigger").click
        expect(page).to have_css(".vn-feed-menu .hot a.active")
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
        trigger = ".vn-browser .vn-feeds__links-trigger"
        filter = ".vn-feed-menu .unassigned a"
        find(trigger).click
        expect(page).to have_css(".vn-feed-menu .latest a")
        find(filter).click
        expect(page).to have_css("#{trigger}.is-selected", text: "Unassigned")
        expect(page).to have_no_css("#navigation-bar .nav-item_unassigned")
        within(".vn-browser") { click_link(topic.title) }
        expect(page).to have_css(".topic-post", text: topic.first_post.raw)
        find(trigger).click
        expect(page).to have_css("#{filter}[aria-current=page]")
      end
    end

    it "keeps sorting off a filtered list after a bulk refresh on a topic" do
      skip "Discourse Assign is not loaded" unless SiteSetting.respond_to?(:assign_enabled)

      SiteSetting.assign_enabled = true
      SiteSetting.assigns_public = true
      sign_in(Fabricate(:admin))
      category = Fabricate(:category, custom_fields: { "enable_unassigned_filter" => "true" })
      topic = Fabricate(:topic_with_op, category:)

      resize_window(width: 1440) do
        visit(category.url)
        find(".vn-feeds__links-trigger").click
        find(".vn-feed-menu .unassigned a").click
        expect(page).to have_css(".vn-feeds__links-trigger", text: "Unassigned")
        within(".vn-browser") { click_link(topic.title) }
        expect(page).to have_css(".topic-post", text: topic.first_post.raw)
        find(".vn-bulk-toggle").click
        find(".vn-row__check input").click
        find(".bulk-select-topics-dropdown-trigger").click
        find(".dropdown-menu .update-notifications").click
        modal = PageObjects::Modals::TopicBulkActions.new
        modal.select_notification_level(NotificationLevels.all[:tracking])
        modal.click_bulk_topics_confirm
        expect(page).to have_no_css(".vn-select-done")
        expect(page).to have_css(".vn-bulk-toggle:enabled")
        expect(page).to have_css(".vn-row[aria-current]", text: topic.title)
        expect(page).to have_no_css(".vn-sort-trigger")
      end
    end

    context "with Topic Voting" do
      fab!(:category)
      fab!(:voter, :user)
      fab!(:voted_topic) { Fabricate(:topic_with_op, category:) }
      fab!(:other_topic) { Fabricate(:topic_with_op, category:) }

      before do
        skip "Topic Voting is not loaded" unless SiteSetting.respond_to?(:topic_voting_enabled)

        SiteSetting.topic_voting_enabled = true
        DiscourseTopicVoting::CategorySetting.create!(category:)
        DiscourseTopicVoting::Vote.create!(user: voter, topic: voted_topic)
        voted_topic.update_vote_count
      end

      def check_voting_feed(name, query, label)
        trigger = ".vn-browser .vn-feeds__links-trigger"
        filter = ".vn-feed-menu .#{name} a"
        visit(category.url)
        find(trigger).click
        expect(page).to have_css(".vn-feed-menu .latest a")
        yield
        find(filter).click
        expect(page).to have_current_path(/\?#{query}\z/)
        feed_url = page.current_url
        expect(page).to have_css(trigger, exact_text: label)
        expect_voting_rows(name)

        within(".vn-browser") { click_link(voted_topic.title) }
        expect(page).to have_css(".topic-post", text: voted_topic.first_post.raw)
        expect(page).to have_css(".vn-row[aria-current]", text: voted_topic.title)
        expect(page).to have_css(trigger, exact_text: label)
        find(trigger).click
        expect(page).to have_css("#{filter}[aria-current=page]")
        page.send_keys(:escape)
        find(".vn-back[href*='#{query}']").click
        expect(page).to have_current_path(feed_url, url: true)
        expect(page).to have_css(trigger, exact_text: label)
        expect_voting_rows(name)
      end

      def expect_voting_rows(name)
        expect(page).to have_css(".vn-row:first-of-type", text: voted_topic.title)
        if name == "my_votes"
          expect(page).to have_no_css(".vn-row", text: other_topic.title)
        else
          expect(page).to have_css(".vn-row", text: other_topic.title)
        end
      end

      it "keeps Votes in split view for guests without offering My Votes" do
        resize_window(width: 1440) do
          check_voting_feed("votes", "order=votes", "Votes") do
            expect(page).to have_no_css(".vn-feed-menu .my_votes")
          end
        end
      end

      it "keeps the member's My Votes filter in split view" do
        sign_in(voter)
        resize_window(width: 1440) do
          check_voting_feed("my_votes", "state=my_votes", "My Votes") do
            expect(page).to have_css(".vn-feed-menu .votes a")
          end
        end
      end
    end
  end
end

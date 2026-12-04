require "test_helper"
require "minitest/mock"

class PublicInformationTest < ActionDispatch::IntegrationTest
  test "configured Post contact channels remain independent in both editions" do
    %w[v1 v2].each do |edition|
      with_information_settings(edition) do
        [ [ "help@example.org", "+1 (920) 555-0123" ], [ "help@example.org", "" ], [ "", "+1 (920) 555-0123" ], [ "", "" ] ].each do |email, phone|
          Rails.configuration.x.stub(:public_contact_email, email) do
            Rails.configuration.x.stub(:public_contact_phone, phone) do
              %w[/membership /veteran-help].each do |path|
                get path
                assert_response :success
                shows_post_phone = path == "/veteran-help" && phone.present?
                assert_select ".post-contact-links a[href='mailto:help@example.org']", count: email.present? ? 1 : 0
                assert_select ".post-contact-links a[href='tel:+19205550123']", count: shows_post_phone ? 1 : 0
                assert_select ".post-contact-links a", count: (email.present? ? 1 : 0) + (shows_post_phone ? 1 : 0)
                assert_select "a[href='mailto:wipost165@gmail.com']", count: 0
                if path == "/veteran-help"
                  assert_select ".post-crisis a[href='tel:988']", text: "Call 988, then press 1"
                  assert_select ".post-crisis a[href='sms:838255']", count: 1
                  assert_select "a[href='tel:9206834055']", count: 1
                  assert_select ".post-contact-unavailable", count: email.blank? && phone.blank? ? 1 : 0
                else
                  assert_select "a[href^='tel:']", count: 0
                  assert_select ".post-join-contact", count: email.present? ? 1 : 0
                  assert_select ".post-join a[href='/visit']", count: 1
                  assert_select "details, summary", count: 0
                  assert_not_includes response.body, "dues and public contact details are being confirmed"
                end
              end
            end
          end
        end
      end
    end
  end

  test "contact with email disabled offers postal mail without an empty contact section" do
    %w[v1 v2].each do |edition|
      with_information_settings(edition) do
        [ "", "+1 (920) 555-0123" ].each do |phone|
          Rails.configuration.x.stub(:public_contact_email, "") do
            Rails.configuration.x.stub(:public_contact_phone, phone) do
              get contact_path
              assert_response :success
              assert_select "a[href^='mailto:'], a[href^='tel:'], .launch-contact-methods", count: 0
              assert_select ".launch-contact-pending, .contact-pending", text: /You can write to the Post at the mailing address below/, count: 1
              assert_not_includes response.body, "Please allow time for a reply."
              assert_includes response.body, "PO Box 11"
              assert_select "a[href='/visit']", minimum: 1
            end
          end
        end
      end
    end
  end

  test "membership omits the service officer phone while veteran help keeps it" do
    %w[v1 v2].each do |edition|
      with_information_settings(edition) do
        get membership_path
        assert_response :success
        assert_select "a[href^='tel:']", count: 0
        assert_not_includes response.body, "860-7478"
        assert_select "a[href='mailto:wipost165@gmail.com']", count: 1

        get veteran_help_path
        assert_response :success
        assert_select "a[href='tel:9208607478']", text: /Call our Service Officer/
        assert_select "a[href='tel:9208607478']", text: /860-7478/
        assert_not_includes response.body, "Call the Post"
        assert_select "a[href='tel:9206834055']", text: "Call 920-683-4055"
        assert_select "a[href='tel:988']", text: "Call 988, then press 1"
        assert_select "a[href='mailto:wipost165@gmail.com']", count: 1
      end
    end
  end

  test "membership has a focusable skip target and leaves the local dues amount off the page and metadata" do
    %w[v1 v2].each do |edition|
      with_information_settings(edition) do
        get membership_path
        assert_response :success
        assert_select "html[lang=en] main", count: 1
        target = css_select("a.skip").sole["href"].delete_prefix("#")
        assert_select "[id=?][tabindex='-1']", target, count: 1
        assert_no_match(/\$\s*\d|\b\d+(?:\.\d{2})?\s+dollars\b/i, response.body)
      end
    end
  end

  test "contact page omits the Post phone number in both editions" do
    %w[v1 v2].each do |edition|
      with_information_settings(edition) do
        Rails.configuration.x.stub(:public_contact_email, "wipost165@gmail.com") do
          Rails.configuration.x.stub(:public_contact_phone, "(920) 860-7478") do
            get contact_path
            assert_response :success
            assert_select "a[href^='tel:']", count: 0
            assert_not_includes response.body, "860-7478"
            assert_select "a[href^='mailto:']", minimum: 1
            assert_select "a[href^='mailto:wipost165@gmail.com']", count: 1
            assert_includes response.body, "The Post is run by volunteers. Please allow time for a reply."
            assert_includes response.body, "PO Box 11"
          end
        end
      end
    end
  end

  test "the Post Facebook page is linked from the footer and the contact page" do
    %w[v1 v2].each do |edition|
      with_information_settings(edition) do
        [ about_path, contact_path ].each do |path|
          get path
          assert_response :success
          assert_select "footer nav a[href='https://www.facebook.com/wiPost165']", text: "Facebook", count: 1
          assert_select "a[href='https://www.facebook.com/wiPost165'][rel], a[href='https://www.facebook.com/wiPost165'][target]", count: 0
          assert_select "script[src*='facebook'], iframe[src*='facebook']", count: 0
          assert_no_match(/fbq\(|connect\.facebook\.net|facebook\.com\/plugins/, response.body)
        end

        get contact_path
        assert_select "main a[href='https://www.facebook.com/wiPost165']", text: "Follow the Post on Facebook", count: 1
        assert_select "section[aria-labelledby='mail-title'] a[href='https://www.facebook.com/wiPost165']", count: 0
        if edition == "v1"
          assert_select ".launch-contact-methods + p a[href='https://www.facebook.com/wiPost165']", text: "Follow the Post on Facebook", count: 1
        else
          assert_select "p.small-note + p.quiet-link a[href='https://www.facebook.com/wiPost165']", text: "Follow the Post on Facebook", count: 1
        end
      end
    end
  end

  test "crisis contact is the first service route and membership stays a separate page" do
    %w[v1 v2].each do |edition|
      with_information_settings(edition) do
        get veteran_help_path
        assert_response :success
        assert_select ".post-page > section:first-of-type.post-crisis", count: 1
        assert_select ".post-page a[href='/membership']", count: 0
        assert_select ".post-page a[href='https://www.veteranscrisisline.net/get-help-now/chat/']", count: 1
        assert_select ".post-page", text: /not emergency lines/
      end
    end
  end

  private

  def with_information_settings(edition, &block)
    Rails.configuration.x.stub(:public_site_edition, edition) do
      Rails.configuration.x.stub(:public_site_preview, true, &block)
    end
  end
end

module HistoryContributionsHelper
  TYPES = {
    "photos" => {
      label: "Photo or document", accepts: "Photos, letters, programs or clippings.",
      needs: [ "Give the year, place, people or group and Post 165’s role. Explain how you know. Cover one occasion at a time.",
        "For each file, describe what it shows, where it came from, who can publish it and whom to credit." ],
      example: "In June 1968 the Post 165 band rehearsed at the Community House in Two Rivers. My sister Alex Example is second from the left holding the drum. I took the picture and wrote the date on the back. The Post may publish it. Credit the Example family."
    },
    "story" => {
      label: "Story or memory", accepts: "A memory of a Post event or member.",
      needs: [ "Give the year, place and people or group. Describe what they did and how Post 165 was involved.",
        "Explain what you remember firsthand, who told you or which record confirms the story." ],
      example: "In June 1968 I helped set up chairs for the Post 165 band at the Community House in Two Rivers. My sister Alex Example played the drum. I remember the month because the concert was the day after my graduation."
    },
    "fix" => {
      label: "Correction", accepts: "A name, date or fact we got wrong.",
      needs: [ "Point to the exact words or caption and give the replacement.",
        "Tell us what confirms the change. For a printed record, give the title, date and page." ],
      example: "The caption says “Summer 1967.” It should say “June 1968.” Page 2 of the June 1968 Post 165 concert program shows this same photo with the date."
    },
    "identify" => {
      label: "Name someone in a photo", accepts: "Someone you recognize in a Post photo.",
      needs: [ "Give the person’s name and point out their exact spot in the photo.",
        "Explain how you recognize them or what record identifies them." ],
      example: "Alex Example is in the front row, second from the left, beside the bass drum. She’s my sister. I was there and our mother wrote Alex’s name on our copy of the photo."
    }
  }.freeze

  def history_field(key, label, hint = nil, options: nil, type: :text, slot: nil, autocomplete: nil)
    id = slot ? "#{key}_#{slot}" : key
    name = slot ? "contribution[attachments][#{slot}][#{key}]" : "contribution[#{key}]"
    value = slot ? @contribution.rows.dig(slot.to_s, :metadata, key) : @contribution.fields[key]
    error = @contribution.errors[id].first
    attrs = { id: "f-#{id}", autocomplete:, required: key != "phone" && !slot, aria: { describedby: "hint-#{id} error-#{id}", invalid: error ? true : nil } }
    input = if options
      select_tag name, options_for_select(options.map { |k, v| [ Array(v).first, k, { "data-hint" => Array(v).second } ] }, value), **attrs, prompt: "Choose one"
    elsif HistoryContribution::LONG_FIELDS.include?(key)
      text_area_tag name, value, **attrs, rows: 3, maxlength: 4_000
    else
      text_field_tag name, value, **attrs, type:, maxlength: 300
    end
    tag.div(class: "hc-field") do
      safe_join([ label_tag("f-#{id}", label), tag.small(hint, id: "hint-#{id}"), input,
        tag.small(error, id: "error-#{id}", class: "hc-error") ])
    end
  end

  def history_check(key, text)
    name = "contribution[#{key}]"
    box = check_box_tag name, "1", @contribution.fields[key], id: "f-#{key}", required: true, aria: { describedby: "error-#{key}" }
    safe_join([ tag.label(safe_join([ box, tag.span(text) ]), class: "hc-check"),
      tag.small(@contribution.errors[key].first, id: "error-#{key}", class: "hc-error") ])
  end

  def history_item_options
    options_for_select(HistoryItem.all.values.map do |item|
      [ item.title, item.key, { "data-photo" => item.photograph?, "data-path" => item.path } ]
    end, @contribution.item&.key)
  end

  def contribution_return
    link_to @target&.path || history_explore_path, class: "hc-back", data: { history_return: true, turbo: false } do
      safe_join([ render("public_site/history/icon", name: :back), @target ? "Back to item" : "Back to history" ])
    end
  end
end

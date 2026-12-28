class HistoryReaderController < PublicSiteController
  def cards
    page = params[:page].to_i
    cards = HistoryReader.cards(page)
    return head :not_found if cards.empty?

    render partial: "public_site/history/cards", locals: { cards: cards }
  end

  def catalog
    render json: HistoryReader.catalog
  end

  private

  def post_history_page? = true
  def public_page_indexable? = false
end

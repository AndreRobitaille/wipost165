class HistoryContributionsController < PublicSiteController
  before_action :keep_private
  rate_limit to: 8, within: 15.minutes, only: :create, with: -> { slow_down }
  rescue_from HistoryIntake::Busy, with: :slow_down
  rescue_from HistoryIntake::Conflict, with: :already_received
  rescue_from HistoryIntake::Invalid, with: :invalid_delivery
  rescue_from HistoryIntake::Unavailable, with: :delivery_uncertain

  def new
    @kind = params.fetch(:kind, "photos")
    @target = HistoryItem.find(params[:item])
    return not_found unless HistoryContribution::FIELDS.key?(@kind)
    return not_found if params.key?(:item) && (!@target || !%w[fix identify].include?(@kind))
    return not_found if @kind == "identify" && @target && !@target.photograph?

    @contribution = HistoryContribution.new("request_id" => SecureRandom.uuid, "kind" => @kind, "item" => @target&.key)
  end

  def create
    values = params.require(:contribution)
    raise ActionController::BadRequest unless values.is_a?(ActionController::Parameters)
    return head :unprocessable_entity if values[:website].present?

    @contribution = HistoryContribution.new(values)
    @kind = @contribution.kind
    return head :bad_request unless HistoryContribution::FIELDS.key?(@kind)
    @target = @contribution.item if values[:fixed] == "1"
    unless @contribution.valid?
      return failure("Please check the marked answers.", :unprocessable_entity)
    end

    @reference = HistoryIntake.new.submit(@contribution)
    if request.format.json?
      render json: { reference: @reference }
    else
      render :received
    end
  end

  private

  def post_history_page? = true
  def public_page_indexable? = false

  def keep_private
    response.set_header("Referrer-Policy", "no-referrer")
    response.set_header("Content-Security-Policy",
      "default-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'; object-src 'none'; img-src 'self' blob:")
  end

  def slow_down
    response.set_header("Retry-After", "900")
    failure("Too many attempts. Wait 15 minutes before trying again.", :too_many_requests)
  end

  def already_received
    failure("The Post received an earlier version. Check your email for the receipt before sending further changes.", :conflict)
  end

  def invalid_delivery
    failure("The Post couldn’t accept these details. Check each file and its description before trying again.", :unprocessable_entity)
  end

  def delivery_uncertain
    failure("We couldn’t confirm delivery. Check for a receipt or try again here with the same answers and files.", :service_unavailable)
  end

  def failure(message, status)
    if request.format.json?
      render json: { message: message, errors: @contribution&.errors&.to_hash || {} }, status: status
    elsif @contribution
      @message = message
      render :new, status: status
    else
      render plain: message, status: status
    end
  end
end

class ContactsController < ApplicationController
  # A bot submission is what hard-bounced the notification address and
  # got it onto Resend's suppression list, which killed the whole channel
  # silently. Three cheap gates guard the form: the honeypot and the time
  # trap below (bots in December 2026 left the honeypot empty but posted
  # faster than any person), and a per-IP cap here. The limiter counts
  # against the controller cache store — Solid Cache in production, so
  # the count is shared across web processes rather than per-Puma-worker.
  rate_limit to: 5, within: 1.hour, only: :create, with: :contact_rate_limited

  def new
    @contact = ContactMessage.new
  end

  def create
    return drop_as_spam("honeypot") if params[:website].present?

    case Contact::FormTimer.check(params[:form_started])
    when :invalid then return drop_as_spam("no timestamp")
    when :too_fast then return drop_as_spam("too fast")
    when :stale then return ask_to_send_again
    end

    # Passed the trap. If the form comes back with errors, its clock keeps
    # running from the first visit, so a quick fix isn't taken for a bot.
    @form_started = params[:form_started]

    @contact = ContactMessage.new(contact_params)

    if @contact.save
      notify(@contact)
      redirect_to contact_path, notice: t("contact.success")
    else
      flash.now[:alert] = t("contact.error")
      render :new, status: :unprocessable_content
    end
  end

  private

  def contact_params
    params.require(:contact_message).permit(:name, :email, :message)
  end

  # Spam (the honeypot or the time trap) gets the same response a human
  # gets — nothing written, nothing sent. An obvious rejection would just
  # teach the bot what to change. The log line carries the reason only,
  # never what was submitted, so the effect can be counted.
  def drop_as_spam(reason)
    Rails.logger.info("contact form dropped as spam: #{reason}")
    redirect_to contact_path, notice: t("contact.success")
  end

  # Re-renders the form rather than a bare 429 so a real person who hit
  # the cap sees an explanation and keeps what they typed.
  def contact_rate_limited
    rerender_with_alert t("contact.rate_limited"), status: :too_many_requests
  end

  # A form open for over a day is a person with an old tab, not a bot:
  # keep what they typed, give the form a fresh timestamp, ask again.
  def ask_to_send_again
    rerender_with_alert t("contact.stale"), status: :unprocessable_content
  end

  def rerender_with_alert(message, status:)
    @contact = ContactMessage.new(params.fetch(:contact_message, {}).permit(:name, :email, :message))
    flash.now[:alert] = message
    render :new, status: status
  end

  # Notification only — the row above is what we actually keep. Enqueue
  # happens after the write and cannot take the submission down with it:
  # a failure here (queue backend unreachable, serialization error) gets
  # logged instead of raised. SMTP failures land in the job rather than
  # this request, and Resend accepts-then-suppresses mail to a bounced
  # recipient without erroring at all, so delivery was never something
  # this action could confirm.
  def notify(contact)
    ContactMailer.contact_message(
      name: contact.name,
      email: contact.email,
      message: contact.message
    ).deliver_later
  rescue StandardError => e
    Rails.logger.error("contact notification failed for ContactMessage ##{contact.id}: #{e.class}: #{e.message}")
  end
end

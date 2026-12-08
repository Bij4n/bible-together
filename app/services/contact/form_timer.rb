# Time trap for the contact form. The form carries a signed note of when
# it was shown; a submission that comes back without one, with a forged
# one, or within a few seconds is a bot. Nobody types a message that fast.
#
# The time is signed rather than given an expiry by the verifier, so a
# stale form (left open for over a day) can be told apart from a forged
# one: a person with an old tab is asked to send again, a bot is not told
# anything.
module Contact
  class FormTimer
    PURPOSE = :contact_form_timer
    MINIMUM = 3.seconds
    MAXIMUM = 1.day

    def self.issue(now: Time.current)
      verifier.generate(now.to_f, purpose: PURPOSE)
    end

    # Returns :ok, :too_fast, :stale or :invalid.
    def self.check(token, now: Time.current)
      shown_at = verifier.verified(token.to_s, purpose: PURPOSE)
      return :invalid unless shown_at.is_a?(Numeric)

      elapsed = now.to_f - shown_at
      return :too_fast if elapsed < MINIMUM
      return :stale if elapsed > MAXIMUM

      :ok
    end

    def self.verifier
      Rails.application.message_verifier(PURPOSE)
    end
    private_class_method :verifier
  end
end

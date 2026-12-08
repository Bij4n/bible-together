require "rails_helper"

RSpec.describe Contact::FormTimer do
  let(:now) { Time.zone.parse("2026-12-08 12:00:00") }

  describe ".check" do
    it "accepts a form sent back a few seconds after it was shown" do
      token = described_class.issue(now: now)

      expect(described_class.check(token, now: now + 4.seconds)).to eq(:ok)
    end

    # Bots post within a second of loading the page. Nobody types a
    # message that fast.
    it "flags a form sent back faster than a person could fill it in" do
      token = described_class.issue(now: now)

      expect(described_class.check(token, now: now + 1.second)).to eq(:too_fast)
    end

    it "flags a form left open for more than a day as stale" do
      token = described_class.issue(now: now)

      expect(described_class.check(token, now: now + 2.days)).to eq(:stale)
    end

    it "treats a missing token as invalid" do
      expect(described_class.check(nil, now: now)).to eq(:invalid)
      expect(described_class.check("", now: now)).to eq(:invalid)
    end

    it "treats a tampered or made-up token as invalid" do
      token = described_class.issue(now: now)

      expect(described_class.check("#{token}x", now: now + 4.seconds)).to eq(:invalid)
      expect(described_class.check("1765195200.0", now: now + 4.seconds)).to eq(:invalid)
    end
  end
end

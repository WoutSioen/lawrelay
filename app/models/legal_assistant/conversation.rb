module LegalAssistant
  class Conversation < ApplicationRecord
    STATUSES = %w[idle pending failed].freeze
    MAX_MESSAGES = 40

    belongs_to :user
    has_many :messages, -> { order(:id) }, class_name: "LegalAssistant::Message", inverse_of: :conversation, dependent: :delete_all

    validates :title, presence: true, length: { maximum: 120 }
    validates :status, inclusion: { in: STATUSES }

    def pending? = status == "pending"
    def failed? = status == "failed"

    def accepts_messages?
      !pending? && messages.size < MAX_MESSAGES
    end

    def ask!(question)
      transaction do
        messages.create!(role: "user", content: question)
        update!(status: "pending", failure_reason: nil)
      end
      LegalAssistantReplyJob.perform_later(self, locale: I18n.locale.to_s)
    end

    def retry!
      return false unless failed? && messages.last&.role == "user"

      update!(status: "pending", failure_reason: nil)
      LegalAssistantReplyJob.perform_later(self, locale: I18n.locale.to_s)
      true
    end
  end
end

module LegalAssistant
  class Message < ApplicationRecord
    ROLES = %w[user assistant].freeze
    MAX_QUESTION_LENGTH = 6_000

    belongs_to :conversation, class_name: "LegalAssistant::Conversation", inverse_of: :messages, touch: true

    validates :role, inclusion: { in: ROLES }
    validates :content, presence: true
    validates :content, length: { maximum: MAX_QUESTION_LENGTH }, if: -> { role == "user" }

    def assistant? = role == "assistant"
  end
end

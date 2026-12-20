module LegalAssistant
  class ConversationsController < ApplicationController
    before_action :require_verified_lawyer
    before_action :set_conversation, only: %i[show retry destroy]

    # Every question is a paid API call: keep usage per lawyer bounded.
    rate_limit to: 30, within: 1.hour, by: -> { current_user.id }, only: %i[create retry],
      with: -> { redirect_to legal_assistant_conversations_path, alert: t("legal_assistant.notices.rate_limited") }

    def index
      @conversations = current_user.legal_assistant_conversations.order(updated_at: :desc).limit(50)
    end

    def show
      @messages = @conversation.messages
    end

    def create
      question = params.dig(:message, :content).to_s.strip
      return redirect_to(legal_assistant_conversations_path, alert: t("legal_assistant.notices.blank")) if question.blank?

      if question.length > LegalAssistant::Message::MAX_QUESTION_LENGTH
        return redirect_to(legal_assistant_conversations_path, alert: t("legal_assistant.notices.too_long", count: LegalAssistant::Message::MAX_QUESTION_LENGTH))
      end

      conversation = current_user.legal_assistant_conversations.create!(title: question.squish.truncate(80))
      conversation.ask!(question)
      redirect_to legal_assistant_conversation_path(conversation)
    end

    def retry
      @conversation.retry!
      redirect_to legal_assistant_conversation_path(@conversation)
    end

    def destroy
      @conversation.destroy!
      redirect_to legal_assistant_conversations_path, notice: t("legal_assistant.notices.deleted")
    end

    private

    def set_conversation
      @conversation = current_user.legal_assistant_conversations.find(params[:id])
    end
  end
end

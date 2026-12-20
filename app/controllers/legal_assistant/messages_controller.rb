module LegalAssistant
  class MessagesController < ApplicationController
    before_action :require_verified_lawyer

    rate_limit to: 30, within: 1.hour, by: -> { current_user.id }, only: :create,
      with: -> { redirect_to legal_assistant_conversation_path(params[:conversation_id]), alert: t("legal_assistant.notices.rate_limited") }

    def create
      conversation = current_user.legal_assistant_conversations.find(params[:conversation_id])
      question = params.dig(:message, :content).to_s.strip

      if question.blank?
        redirect_to legal_assistant_conversation_path(conversation), alert: t("legal_assistant.notices.blank")
      elsif !conversation.accepts_messages?
        redirect_to legal_assistant_conversation_path(conversation), alert: t("legal_assistant.notices.closed")
      else
        conversation.ask!(question)
        redirect_to legal_assistant_conversation_path(conversation)
      end
    rescue ActiveRecord::RecordInvalid
      redirect_to legal_assistant_conversation_path(conversation), alert: t("legal_assistant.notices.too_long", count: LegalAssistant::Message::MAX_QUESTION_LENGTH)
    end
  end
end

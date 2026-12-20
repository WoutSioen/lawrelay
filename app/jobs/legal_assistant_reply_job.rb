class LegalAssistantReplyJob < ApplicationJob
  queue_as :default

  # One attempt per question: a retry would bill the same request again, and
  # the lawyer can simply ask again from the page.
  discard_on ActiveJob::DeserializationError

  def perform(conversation, locale: nil, responder: LegalAssistant::Responder.new)
    return unless conversation.pending?

    reply = responder.reply(conversation, locale: locale || conversation.user.locale || I18n.default_locale)
    conversation.transaction do
      conversation.messages.create!(role: "assistant", content: reply.text, api_content: reply.api_content, model: reply.model)
      conversation.update!(status: "idle", failure_reason: nil)
    end
  rescue LegalAssistant::Responder::Refused
    conversation.update!(status: "failed", failure_reason: "refused")
  rescue LegalAssistant::Responder::Error => error
    Rails.logger.warn("[legal_assistant] conversation=#{conversation.id} #{error.class.name.demodulize}: #{error.message}")
    conversation.update!(status: "failed", failure_reason: "unavailable")
  end
end

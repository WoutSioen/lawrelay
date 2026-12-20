require "test_helper"
require_relative "../support/marketplace_test_factory"

class LegalAssistantConversationsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include MarketplaceTestFactory

  setup do
    @account = create_marketplace_account(prefix: "assistant")
    sign_in_as(@account.user)
  end

  test "a verified lawyer sees the assistant" do
    get legal_assistant_conversations_path(locale: :nl)

    assert_response :success
    assert_select "h1", text: I18n.t("legal_assistant.title", locale: :nl)
    assert_select "textarea[name='message[content]']"
  end

  test "an unverified lawyer is sent to verification" do
    sign_out
    sign_in_as(create_marketplace_account(prefix: "assistant-pending", verified: false).user)

    get legal_assistant_conversations_path(locale: :en)

    assert_redirected_to verification_status_path(locale: :en)
  end

  test "asking a question starts a conversation and queues the reply" do
    assert_enqueued_with(job: LegalAssistantReplyJob) do
      post legal_assistant_conversations_path(locale: :fr), params: { message: { content: "Quel est le délai d'appel contre un jugement du juge de paix ?" } }
    end

    conversation = @account.user.legal_assistant_conversations.sole
    assert_redirected_to legal_assistant_conversation_path(conversation, locale: :fr)
    assert conversation.pending?
    assert_equal [ "user" ], conversation.messages.pluck(:role)

    get legal_assistant_conversation_path(conversation, locale: :fr)
    assert_select "meta[http-equiv='refresh']"
    assert_select ".assistant-message--pending"
  end

  test "blank and oversized questions are refused" do
    assert_no_enqueued_jobs do
      post legal_assistant_conversations_path(locale: :en), params: { message: { content: "  " } }
      post legal_assistant_conversations_path(locale: :en), params: { message: { content: "a" * 6_001 } }
    end
    assert_equal 0, LegalAssistant::Conversation.count
  end

  test "follow-up questions wait for the pending answer" do
    conversation = @account.user.legal_assistant_conversations.create!(title: "Huur")
    conversation.messages.create!(role: "user", content: "Opzegtermijn huur Vlaanderen?")
    conversation.messages.create!(role: "assistant", content: "Drie maanden.")

    assert_enqueued_jobs 1 do
      post legal_assistant_conversation_messages_path(conversation, locale: :nl), params: { message: { content: "En voor de verhuurder?" } }
      post legal_assistant_conversation_messages_path(conversation, locale: :nl), params: { message: { content: "Nog een vraag" } }
    end
    assert_equal %w[user assistant user], conversation.reload.messages.pluck(:role)
  end

  test "lawyers cannot see or change each other's conversations" do
    other = create_marketplace_account(prefix: "assistant-other").user
    conversation = other.legal_assistant_conversations.create!(title: "Privé")

    get legal_assistant_conversation_path(conversation, locale: :en)
    assert_response :not_found
    post legal_assistant_conversation_messages_path(conversation, locale: :en), params: { message: { content: "Hallo" } }
    assert_response :not_found
    delete legal_assistant_conversation_path(conversation, locale: :en)
    assert_response :not_found
    assert LegalAssistant::Conversation.exists?(conversation.id)
  end

  test "a failed answer can be retried and a conversation deleted" do
    conversation = @account.user.legal_assistant_conversations.create!(title: "Termijn", status: "failed", failure_reason: "unavailable")
    conversation.messages.create!(role: "user", content: "Termijn verzet?")

    get legal_assistant_conversation_path(conversation, locale: :en)
    assert_select ".assistant-failure", text: /#{Regexp.escape(I18n.t("legal_assistant.failures.unavailable", locale: :en))}/

    assert_enqueued_with(job: LegalAssistantReplyJob) do
      post retry_legal_assistant_conversation_path(conversation, locale: :en)
    end
    assert conversation.reload.pending?

    delete legal_assistant_conversation_path(conversation, locale: :en)
    assert_redirected_to legal_assistant_conversations_path(locale: :en)
    assert_not LegalAssistant::Conversation.exists?(conversation.id)
  end

  test "answers are shown escaped" do
    conversation = @account.user.legal_assistant_conversations.create!(title: "XSS")
    conversation.messages.create!(role: "user", content: "Vraag")
    conversation.messages.create!(role: "assistant", content: "<script>alert(1)</script> Art. 1050 Ger.W.")

    get legal_assistant_conversation_path(conversation, locale: :nl)

    assert_select ".assistant-message--assistant script", count: 0
    assert_select ".assistant-message--assistant", text: /Art\. 1050 Ger\.W\./
  end
end

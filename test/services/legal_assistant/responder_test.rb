require "test_helper"
require_relative "../../support/marketplace_test_factory"

class LegalAssistant::ResponderTest < ActiveSupport::TestCase
  include MarketplaceTestFactory

  FakeBlock = Struct.new(:type, :text, keyword_init: true) do
    def deep_to_h = { type: type.to_s, text: text }
  end
  FakeResponse = Struct.new(:content, :stop_reason, :stop_details, :model, keyword_init: true)

  class FakeClient
    attr_reader :requests

    def initialize(response) = (@response, @requests = response, [])
    def beta = self
    def messages = self

    def create(**params)
      @requests << params
      @response.respond_to?(:call) ? @response.call : @response
    end
  end

  setup do
    @user = create_marketplace_account(prefix: "responder").user
    @conversation = @user.legal_assistant_conversations.create!(title: "Beroep", status: "pending")
    @conversation.messages.create!(role: "user", content: "Termijn hoger beroep vrederechter?")
    @conversation.messages.create!(role: "assistant", content: "Eén maand.", api_content: [ { "type" => "thinking", "thinking" => "", "signature" => "sig" }, { "type" => "text", "text" => "Eén maand." } ])
    @conversation.messages.create!(role: "user", content: "Vanaf wanneer loopt die?")
  end

  test "sends the conversation unchanged with the Belgian lawyer instructions" do
    client = FakeClient.new(FakeResponse.new(content: [ FakeBlock.new(type: :text, text: "Vanaf de betekening (art. 1051 Ger.W.).") ], stop_reason: :end_turn, model: :"claude-opus-5-5"))

    reply = LegalAssistant::Responder.new(client:).reply(@conversation, locale: "nl")

    assert_equal "Vanaf de betekening (art. 1051 Ger.W.).", reply.text
    request = client.requests.sole
    assert_equal :"claude-opus-5-5", request[:model]
    assert_includes request[:system_].first[:text], "Belgian lawyer"
    assert_includes request[:system_].last[:text], "Dutch"
    assert_equal :default, request[:fallbacks]
    assert_equal %w[user assistant user], request[:messages].map { _1[:role] }
    assert_equal "thinking", request[:messages].second[:content].first["type"], "assistant turns are replayed with their thinking blocks"
  end

  test "reports a refusal" do
    client = FakeClient.new(FakeResponse.new(content: [], stop_reason: :refusal, stop_details: nil, model: :"claude-opus-5-5"))

    assert_raises(LegalAssistant::Responder::Refused) { LegalAssistant::Responder.new(client:).reply(@conversation) }
  end

  test "the job stores the answer, or marks the conversation as failed" do
    responder = Struct.new(:result) do
      def reply(*, **)
        raise result if result.is_a?(Exception)

        result
      end
    end

    LegalAssistantReplyJob.perform_now(@conversation, responder: responder.new(LegalAssistant::Responder::Reply.new(text: "Antwoord", api_content: [ { "type" => "text", "text" => "Antwoord" } ], model: "claude-opus-5-5")))
    assert_equal "idle", @conversation.reload.status
    assert_equal "Antwoord", @conversation.messages.last.content

    @conversation.messages.create!(role: "user", content: "Nog iets?")
    @conversation.update!(status: "pending")
    LegalAssistantReplyJob.perform_now(@conversation, responder: responder.new(LegalAssistant::Responder::Unavailable.new("busy")))
    assert_equal [ "failed", "unavailable" ], [ @conversation.reload.status, @conversation.failure_reason ]
  end
end

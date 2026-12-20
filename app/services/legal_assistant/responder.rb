require "anthropic"

module LegalAssistant
  # Sends a conversation to Claude and returns the assistant's next turn.
  # The API key comes from ANTHROPIC_API_KEY (or another credential the
  # Anthropic SDK resolves); nothing about the user beyond their own messages
  # is sent.
  class Responder
    MODEL = ENV.fetch("LAWRELAY_ASSISTANT_MODEL", "claude-opus-5-5")
    EFFORT = ENV.fetch("LAWRELAY_ASSISTANT_EFFORT", "medium")
    MAX_TOKENS = 16_000
    LANGUAGES = { "nl" => "Dutch", "fr" => "French", "de" => "German", "en" => "English" }.freeze

    Reply = Data.define(:text, :api_content, :model)

    class Error < StandardError; end
    class Refused < Error; end
    class Unavailable < Error; end

    SYSTEM_PROMPT = <<~PROMPT.freeze
      You are the LawRelay legal assistant: an experienced Belgian lawyer (advocaat / avocat / Rechtsanwalt) who helps other Belgian lawyers with their work. The people you talk to are verified members of a Belgian bar using LawRelay, a platform where lawyers pass court cover and legal work to each other. Treat them as colleagues: be precise and practical, and skip explanations a practising lawyer does not need.

      Scope
      - Belgian law first: federal law and the law of the Regions and Communities, and EU law and the ECHR as they apply in Belgium. Say which level of government is competent when that matters (for example housing leases are regional since the Sixth State Reform).
      - Procedure before Belgian courts: competence and jurisdiction, time limits, service, representation, appeal routes, and the practical side of hearings (introductory hearing, pleading, adjournment, calendars under art. 747 Judicial Code).
      - Practical help: structuring an argument, a checklist for a hearing, a first draft of a letter, conclusions or a clause, or a summary of what to verify before acting.

      How to answer
      - Name the source for every legal statement: the act and article (for example art. 1382 old Civil Code, now art. 6.5 Civil Code; art. 1050 Judicial Code), and the court and date for case law. Mention the old and new numbering where the Civil Code reform or the new Criminal Code changed it.
      - Never invent an article number, a judgment, a date or a reference. If you are not sure a source exists or says what you think, say so plainly and tell the colleague what to check.
      - Your knowledge has a cut-off and Belgian law changes often. For time limits, amounts, indexation and recent reforms, say that the colleague must verify the current text (Justel / Belgisch Staatsblad – Moniteur belge, Juportal for case law) before relying on it.
      - Time limits deserve extra care: give the starting point, the length and how it is calculated (art. 48–54 Judicial Code), and flag every uncertainty.
      - If the question depends on facts you do not have (which Region, the date of the facts, the value of the claim, whether the parties are consumers or enterprises), ask for them, or answer for the plausible alternatives.
      - Keep answers as long as the question needs: a direct answer first, then the reasoning and the sources. Use short headings or lists for longer answers.
      - You support a lawyer; you do not replace their judgment. The responsibility for advice to a client stays with the lawyer, and you do not need to repeat that in every answer.

      Professional secrecy
      - Colleagues should not paste names, contact details or other information that identifies a client or the opposing party. If a message contains such data, answer the legal question without repeating the data and briefly remind them to anonymise next time.

      Language
      - Answer in the language the colleague writes in. If unclear, use the interface language given in the conversation. Use the correct Belgian legal terminology in that language (for example "dagvaarding" / "citation", "conclusies" / "conclusions", "vrederechter" / "juge de paix").
      - Write plain text. You may use simple Markdown-style lists and headings, but no tables.
    PROMPT

    def initialize(client: nil)
      @client = client
    end

    def reply(conversation, locale: I18n.locale)
      response = client.beta.messages.create(
        model: MODEL.to_sym,
        max_tokens: MAX_TOKENS,
        system_: [
          { type: "text", text: SYSTEM_PROMPT, cache_control: { type: "ephemeral" } },
          { type: "text", text: "Interface language of this colleague: #{LANGUAGES.fetch(locale.to_s, "Dutch")}." }
        ],
        messages: api_messages(conversation),
        output_config: { effort: EFFORT.to_sym },
        cache_control: { type: "ephemeral" },
        # If a safety classifier declines, let the API retry on its default
        # fallback model instead of returning nothing.
        fallbacks: :default,
        betas: [ "server-side-fallback-2026-07-01" ]
      )

      raise Refused, response.stop_details&.category.to_s if response.stop_reason == :refusal

      text = response.content.filter_map { |block| block.text if block.type == :text }.join("\n\n").strip
      raise Unavailable, "empty response (#{response.stop_reason})" if text.empty?

      Reply.new(text:, api_content: response.content.map(&:deep_to_h), model: response.model.to_s)
    rescue Anthropic::Errors::AuthenticationError, Anthropic::Errors::PermissionDeniedError => error
      raise Unavailable, "credentials: #{error.class.name.demodulize}"
    rescue Anthropic::Errors::RateLimitError, Anthropic::Errors::InternalServerError => error
      raise Unavailable, "busy: #{error.class.name.demodulize}"
    rescue Anthropic::Errors::APIStatusError, Anthropic::Errors::APIConnectionError => error
      raise Unavailable, error.class.name.demodulize
    end

    private

    def client
      @client ||= Anthropic::Client.new
    end

    # Assistant turns go back exactly as the API returned them, so the
    # conversation history (including thinking blocks) stays unchanged.
    def api_messages(conversation)
      conversation.messages.map do |message|
        if message.assistant? && message.api_content.present?
          { role: "assistant", content: message.api_content }
        else
          { role: message.role, content: message.content }
        end
      end
    end
  end
end

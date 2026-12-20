# Sends a few real questions to the legal assistant and prints the answers.
# Nothing is written to the database. Each run makes paid API calls.
#
#   ANTHROPIC_API_KEY=... bin/rails runner script/dev/legal_assistant_smoke.rb
#
# Check the answers by hand: are the articles right, does it flag what to
# verify, does it answer in the language of the question?
abort "Set ANTHROPIC_API_KEY first." if ENV["ANTHROPIC_API_KEY"].blank?

QUESTIONS = [
  { locale: "nl", turns: [
    "Binnen welke termijn moet ik hoger beroep instellen tegen een vonnis van de vrederechter, en vanaf wanneer loopt die termijn?",
    "En als het vonnis bij gerechtsbrief werd ter kennis gebracht in plaats van betekend?"
  ] },
  { locale: "fr", turns: [ "Quel est le délai de préavis pour un locataire qui résilie un bail de résidence principale de neuf ans à Bruxelles après deux ans ?" ] },
  { locale: "nl", turns: [ "Mijn cliënt Jan Peeters uit Gent kreeg ontslag om dringende reden. Binnen welke termijn moest de werkgever de redenen meedelen?" ] }
]

responder = LegalAssistant::Responder.new

QUESTIONS.each_with_index do |question, index|
  conversation = LegalAssistant::Conversation.new(title: "smoke #{index + 1}")
  question[:turns].each do |turn|
    conversation.messages.build(role: "user", content: turn)
    puts "=" * 80, "[#{question[:locale]}] VRAAG: #{turn}", "-" * 80
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    reply = responder.reply(conversation, locale: question[:locale])
    seconds = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(1)
    puts reply.text, "", "(model #{reply.model}, #{seconds}s, blocks: #{reply.api_content.map { _1[:type] || _1["type"] }.join(", ")})"
    conversation.messages.build(role: "assistant", content: reply.text, api_content: reply.api_content.as_json, model: reply.model)
  rescue LegalAssistant::Responder::Error => error
    puts "FOUT: #{error.class.name.demodulize}: #{error.message}"
    break
  end
end

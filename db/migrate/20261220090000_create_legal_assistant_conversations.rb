class CreateLegalAssistantConversations < ActiveRecord::Migration[8.1]
  def change
    create_table :legal_assistant_conversations do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :title, null: false
      t.string :status, null: false, default: "idle"
      t.string :failure_reason
      t.timestamps
      t.index %i[user_id updated_at]
    end

    create_table :legal_assistant_messages do |t|
      t.references :conversation, null: false, foreign_key: { to_table: :legal_assistant_conversations, on_delete: :cascade }
      t.string :role, null: false
      t.text :content, null: false
      # The assistant turn exactly as the API returned it (thinking blocks
      # included), so later turns replay the conversation unchanged.
      t.json :api_content
      t.string :model
      t.timestamps
    end
  end
end

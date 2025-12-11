class CreatePosts < ActiveRecord::Migration[7.1]
  def change
    create_table :posts do |t|
      t.references :user, null: false, foreign_key: true
      t.references :category, null: false, foreign_key: true
      t.string :title, null: false
      t.text :content, null: false
      t.text :cause
      t.text :solution
      t.text :learning
      t.boolean :ai_evaluated, default: false

      t.timestamps
    end
  end
end

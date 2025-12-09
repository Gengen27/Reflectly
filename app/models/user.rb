class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable

  has_many :posts, dependent: :destroy
  has_many :ai_scores, through: :posts

  validates :name, presence: true
  validates :mentor_personality, inclusion: { in: %w[balanced strict supportive analytical] }
end

# Re_Mind アプリケーション開発手順書

## 概要
失敗を学びに変えるAI搭載の振り返りアプリケーション「Re_Mind」の開発手順をまとめています。

---

## 目次
1. [環境セットアップ](#1-環境セットアップ)
2. [データベース設計とマイグレーション](#2-データベース設計とマイグレーション)
3. [認証システムの実装](#3-認証システムの実装)
4. [モデルの作成](#4-モデルの作成)
5. [コントローラーとルーティング](#5-コントローラーとルーティング)
6. [AI評価システムの実装](#6-ai評価システムの実装)
7. [リマインド機能の実装](#7-リマインド機能の実装)
8. [ビューの作成](#8-ビューの作成)
9. [フロントエンドの実装](#9-フロントエンドの実装)
10. [テストの実装](#10-テストの実装)
11. [デプロイ準備](#11-デプロイ準備)

---

## 1. 環境セットアップ

### 1.1 必要なGemの追加

`Gemfile`に以下を追加：

```ruby
# 認証システム
gem 'devise'

# PostgreSQL
gem 'pg', '~> 1.1'

# OpenAI API
gem 'ruby-openai', '~> 6.0'

# バックグラウンドジョブ（リマインド用）
gem 'sidekiq'
gem 'redis'

# 日時処理
gem 'whenever' # cronジョブ管理（オプション）

# グラフ表示用
gem 'chartkick'
gem 'groupdate'

# その他
gem 'dotenv-rails' # 環境変数管理（開発用）
```

### 1.2 データベースの変更

`config/database.yml`をPostgreSQL用に変更：

```yaml
default: &default
  adapter: postgresql
  encoding: unicode
  pool: <%= ENV.fetch("RAILS_MAX_THREADS") { 5 } %>
  username: <%= ENV.fetch("DATABASE_USERNAME") { "postgres" } %>
  password: <%= ENV.fetch("DATABASE_PASSWORD") { "" } %>
  host: <%= ENV.fetch("DATABASE_HOST") { "localhost" } %>

development:
  <<: *default
  database: reflectly_development

test:
  <<: *default
  database: reflectly_test

production:
  <<: *default
  database: reflectly_production
  url: <%= ENV['DATABASE_URL'] %>
```

### 1.3 環境変数の設定

`.env`ファイルを作成（`.gitignore`に追加）：

```
OPENAI_API_KEY=your_openai_api_key_here
DATABASE_USERNAME=postgres
DATABASE_PASSWORD=your_password
REDIS_URL=redis://localhost:6379/0
```

### 1.4 インストール

```bash
bundle install
rails db:create
```

---

## 2. データベース設計とマイグレーション

### 2.1 Userテーブル（Deviseで自動生成）

```bash
rails generate devise:install
rails generate devise User name:string mentor_personality:string
```

マイグレーションファイルを編集：

```ruby
class DeviseCreateUsers < ActiveRecord::Migration[7.0]
  def change
    create_table :users do |t|
      t.string :email, null: false, default: ""
      t.string :encrypted_password, null: false, default: ""
      t.string :name
      t.string :mentor_personality, default: 'balanced'
      
      # Deviseの標準カラム
      t.string :reset_password_token
      t.datetime :reset_password_sent_at
      t.datetime :remember_created_at
      t.timestamps null: false
    end

    add_index :users, :email, unique: true
    add_index :users, :reset_password_token, unique: true
  end
end
```

### 2.2 Categoryテーブル

```bash
rails generate migration CreateCategories name:string color:string description:text
```

マイグレーションファイル：

```ruby
class CreateCategories < ActiveRecord::Migration[7.0]
  def change
    create_table :categories do |t|
      t.string :name, null: false
      t.string :color
      t.text :description
      t.timestamps
    end
  end
end
```

### 2.3 Postテーブル

```bash
rails generate migration CreatePosts user:references category:references title:string content:text cause:text solution:text learning:text ai_evaluated:boolean
```

マイグレーションファイル：

```ruby
class CreatePosts < ActiveRecord::Migration[7.0]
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
```

### 2.4 AiScoreテーブル

```bash
rails generate migration CreateAiScores post:references total_score:integer cause_analysis_score:integer solution_specificity_score:integer learning_articulation_score:integer prevention_awareness_score:integer feedback_comment:text model_version:string
```

マイグレーションファイル：

```ruby
class CreateAiScores < ActiveRecord::Migration[7.0]
  def change
    create_table :ai_scores do |t|
      t.references :post, null: false, foreign_key: true
      t.integer :total_score, null: false
      t.integer :cause_analysis_score
      t.integer :solution_specificity_score
      t.integer :learning_articulation_score
      t.integer :prevention_awareness_score
      t.text :feedback_comment
      t.string :model_version
      t.timestamps
    end
  end
end
```

### 2.5 Reminderテーブル（リマインド機能用）

```bash
rails generate migration CreateReminders post:references reminder_type:integer scheduled_at:datetime completed_at:datetime completed:boolean
```

マイグレーションファイル：

```ruby
class CreateReminders < ActiveRecord::Migration[7.0]
  def change
    create_table :reminders do |t|
      t.references :post, null: false, foreign_key: true
      t.integer :reminder_type, null: false # 1: 1日後, 2: 3日後, 3: 7日後, 4: 30日後, 5: 90日後
      t.datetime :scheduled_at, null: false
      t.datetime :completed_at
      t.boolean :completed, default: false
      t.timestamps
    end
    
    add_index :reminders, :scheduled_at
    add_index :reminders, :completed
  end
end
```

### 2.6 ReminderChecklistテーブル（チェックリスト回答用）

```bash
rails generate migration CreateReminderChecklists reminder:references question:text answer:text
```

マイグレーションファイル：

```ruby
class CreateReminderChecklists < ActiveRecord::Migration[7.0]
  def change
    create_table :reminder_checklists do |t|
      t.references :reminder, null: false, foreign_key: true
      t.text :question
      t.text :answer
      t.timestamps
    end
  end
end
```

### 2.7 マイグレーション実行

```bash
rails db:migrate
```

---

## 3. 認証システムの実装

### 3.1 Deviseの設定

`config/initializers/devise.rb`を確認・調整

### 3.2 ApplicationControllerの設定

`app/controllers/application_controller.rb`：

```ruby
class ApplicationController < ActionController::Base
  before_action :configure_permitted_parameters, if: :devise_controller?

  protected

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [:name])
    devise_parameter_sanitizer.permit(:account_update, keys: [:name, :mentor_personality])
  end
end
```

---

## 4. モデルの作成

### 4.1 Userモデル

`app/models/user.rb`：

```ruby
class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable

  has_many :posts, dependent: :destroy
  has_many :ai_scores, through: :posts

  validates :name, presence: true
  validates :mentor_personality, inclusion: { in: %w[balanced strict supportive analytical] }
end
```

### 4.2 Categoryモデル

`app/models/category.rb`：

```ruby
class Category < ApplicationRecord
  has_many :posts, dependent: :destroy

  validates :name, presence: true, uniqueness: true
end
```

### 4.3 Postモデル

`app/models/post.rb`：

```ruby
class Post < ApplicationRecord
  belongs_to :user
  belongs_to :category
  has_one :ai_score, dependent: :destroy
  has_many :reminders, dependent: :destroy

  validates :title, presence: true
  validates :content, presence: true

  after_create :create_reminders, if: -> { ai_evaluated? }

  def create_reminders
    reminder_intervals = [1, 3, 7, 30, 90] # 日数
    reminder_intervals.each_with_index do |days, index|
      Reminder.create!(
        post: self,
        reminder_type: index + 1,
        scheduled_at: created_at + days.days
      )
    end
  end
end
```

### 4.4 AiScoreモデル

`app/models/ai_score.rb`：

```ruby
class AiScore < ApplicationRecord
  belongs_to :post

  validates :total_score, presence: true, inclusion: { in: 0..100 }

  def rank
    case total_score
    when 90..100 then 'S'
    when 80..89 then 'A'
    when 70..79 then 'B'
    when 60..69 then 'C'
    when 50..59 then 'D'
    else 'E'
    end
  end
end
```

### 4.5 Reminderモデル

`app/models/reminder.rb`：

```ruby
class Reminder < ApplicationRecord
  belongs_to :post
  has_many :reminder_checklists, dependent: :destroy

  enum reminder_type: {
    day_1: 1,
    day_3: 2,
    day_7: 3,
    day_30: 4,
    day_90: 5
  }

  scope :pending, -> { where(completed: false).where('scheduled_at <= ?', Time.current) }
  scope :upcoming, -> { where(completed: false).where('scheduled_at > ?', Time.current) }

  def complete!
    update(completed: true, completed_at: Time.current)
  end
end
```

### 4.6 ReminderChecklistモデル

`app/models/reminder_checklist.rb`：

```ruby
class ReminderChecklist < ApplicationRecord
  belongs_to :reminder
end
```

### 4.7 シードデータの作成

`db/seeds.rb`：

```ruby
# カテゴリの作成
categories = [
  { name: '仕事', color: '#3B82F6', description: '仕事に関する失敗' },
  { name: '学習', color: '#10B981', description: '学習・勉強に関する失敗' },
  { name: '人間関係', color: '#F59E0B', description: '人間関係に関する失敗' },
  { name: '健康', color: '#EF4444', description: '健康・生活習慣に関する失敗' },
  { name: 'その他', color: '#6B7280', description: 'その他の失敗' }
]

categories.each do |cat|
  Category.find_or_create_by(name: cat[:name]) do |c|
    c.color = cat[:color]
    c.description = cat[:description]
  end
end
```

実行：

```bash
rails db:seed
```

---

## 5. コントローラーとルーティング

### 5.1 ルーティング設定

`config/routes.rb`：

```ruby
Rails.application.routes.draw do
  devise_for :users

  root 'dashboard#index'

  resources :posts do
    member do
      post :evaluate_ai
    end
    resources :reminders, only: [:show, :update] do
      resources :reminder_checklists, only: [:create, :update]
    end
  end

  resources :categories, only: [:index]

  get 'dashboard', to: 'dashboard#index'
  get 'reflections', to: 'reflections#index'
  post 'reflections/generate_summary', to: 'reflections#generate_summary'
end
```

### 5.2 DashboardController

`app/controllers/dashboard_controller.rb`：

```ruby
class DashboardController < ApplicationController
  before_action :authenticate_user!

  def index
    @posts = current_user.posts.includes(:category, :ai_score).order(created_at: :desc).limit(10)
    @pending_reminders = current_user.posts.joins(:reminders)
                                      .where(reminders: { completed: false })
                                      .where('reminders.scheduled_at <= ?', Time.current)
                                      .count
    @total_score = current_user.posts.joins(:ai_score)
                                .average('ai_scores.total_score') || 0
  end
end
```

### 5.3 PostsController

`app/controllers/posts_controller.rb`：

```ruby
class PostsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_post, only: [:show, :edit, :update, :destroy, :evaluate_ai]

  def index
    @posts = current_user.posts.includes(:category, :ai_score).order(created_at: :desc)
  end

  def show
    @reminders = @post.reminders.order(:scheduled_at)
  end

  def new
    @post = current_user.posts.build
    @categories = Category.all
  end

  def create
    @post = current_user.posts.build(post_params)
    @categories = Category.all

    if @post.save
      if params[:auto_evaluate] == '1'
        AiEvaluationJob.perform_later(@post.id)
      end
      redirect_to @post, notice: '投稿が作成されました。'
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @categories = Category.all
  end

  def update
    if @post.update(post_params)
      redirect_to @post, notice: '投稿が更新されました。'
    else
      @categories = Category.all
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @post.destroy
    redirect_to posts_path, notice: '投稿が削除されました。'
  end

  def evaluate_ai
    AiEvaluationJob.perform_later(@post.id)
    redirect_to @post, notice: 'AI評価を開始しました。'
  end

  private

  def set_post
    @post = current_user.posts.find(params[:id])
  end

  def post_params
    params.require(:post).permit(:title, :content, :cause, :solution, :learning, :category_id, :ai_evaluated)
  end
end
```

### 5.4 RemindersController

`app/controllers/reminders_controller.rb`：

```ruby
class RemindersController < ApplicationController
  before_action :authenticate_user!
  before_action :set_reminder

  def show
    @checklist_questions = generate_checklist_questions
  end

  def update
    if params[:checklist_answers].present?
      params[:checklist_answers].each do |index, answer_data|
        ReminderChecklist.create!(
          reminder: @reminder,
          question: answer_data[:question],
          answer: answer_data[:answer]
        )
      end
    end

    @reminder.complete!
    redirect_to post_path(@reminder.post), notice: '振り返りを完了しました。'
  end

  private

  def set_reminder
    @reminder = Reminder.joins(:post).where(posts: { user_id: current_user.id }).find(params[:id])
  end

  def generate_checklist_questions
    # AIでチェックリストを生成（簡易版）
    [
      "この失敗から学んだことを実践できていますか？",
      "同じような状況で、今回の対策を活かせそうですか？",
      "他に改善できる点はありますか？"
    ]
  end
end
```

### 5.5 ReflectionsController

`app/controllers/reflections_controller.rb`：

```ruby
class ReflectionsController < ApplicationController
  before_action :authenticate_user!

  def index
    @posts = current_user.posts.includes(:ai_score).order(created_at: :desc)
    @scores_by_date = current_user.posts.joins(:ai_score)
                                   .group_by_day(:created_at)
                                   .average('ai_scores.total_score')
  end

  def generate_summary
    posts = current_user.posts.includes(:ai_score)
                        .where(created_at: params[:start_date]..params[:end_date])
    
    summary = AiSummaryService.new(posts, current_user).generate
    
    render json: { summary: summary }
  end
end
```

---

## 6. AI評価システムの実装

### 6.1 AI評価サービス

`app/services/ai_evaluation_service.rb`：

```ruby
class AiEvaluationService
  def initialize(post, user)
    @post = post
    @user = user
  end

  def evaluate
    client = OpenAI::Client.new(access_token: ENV['OPENAI_API_KEY'])
    
    prompt = build_evaluation_prompt
    
    response = client.chat(
      parameters: {
        model: "gpt-4-turbo-preview",
        messages: [
          {
            role: "system",
            content: system_prompt
          },
          {
            role: "user",
            content: prompt
          }
        ],
        temperature: 0.7
      }
    )

    parse_response(response.dig("choices", 0, "message", "content"))
  end

  private

  def system_prompt
    personality_prompts = {
      'balanced' => 'バランスの取れた、建設的なフィードバックを提供してください。',
      'strict' => '厳格で、改善点を明確に指摘するフィードバックを提供してください。',
      'supportive' => '優しく、励ましの言葉を含むフィードバックを提供してください。',
      'analytical' => '分析的で、データに基づいたフィードバックを提供してください。'
    }
    
    base_prompt = <<~PROMPT
      あなたは失敗から学ぶことを支援するAIメンターです。
      #{personality_prompts[@user.mentor_personality || 'balanced']}
      
      以下の4つの基準で0-100点のスコアを付けてください：
      1. 原因分析の深さ（0-25点）
      2. 対策の具体性（0-25点）
      3. 学びの言語化力（0-25点）
      4. 再発防止意識（0-25点）
      
      回答は以下のJSON形式で返してください：
      {
        "cause_analysis_score": 点数,
        "solution_specificity_score": 点数,
        "learning_articulation_score": 点数,
        "prevention_awareness_score": 点数,
        "total_score": 合計点数,
        "feedback_comment": "フィードバックコメント"
      }
    PROMPT
    
    base_prompt
  end

  def build_evaluation_prompt
    <<~PROMPT
      以下の失敗ログを評価してください：
      
      タイトル: #{@post.title}
      内容: #{@post.content}
      原因: #{@post.cause}
      対策: #{@post.solution}
      学び: #{@post.learning}
    PROMPT
  end

  def parse_response(content)
    json_match = content.match(/\{[\s\S]*\}/)
    return default_scores unless json_match

    JSON.parse(json_match[0])
  rescue JSON::ParserError
    default_scores
  end

  def default_scores
    {
      "cause_analysis_score" => 0,
      "solution_specificity_score" => 0,
      "learning_articulation_score" => 0,
      "prevention_awareness_score" => 0,
      "total_score" => 0,
      "feedback_comment" => "評価に失敗しました。"
    }
  end
end
```

### 6.2 バックグラウンドジョブ

`app/jobs/ai_evaluation_job.rb`：

```ruby
class AiEvaluationJob < ApplicationJob
  queue_as :default

  def perform(post_id)
    post = Post.find(post_id)
    user = post.user
    
    service = AiEvaluationService.new(post, user)
    result = service.evaluate
    
    ai_score = post.build_ai_score(
      total_score: result['total_score'],
      cause_analysis_score: result['cause_analysis_score'],
      solution_specificity_score: result['solution_specificity_score'],
      learning_articulation_score: result['learning_articulation_score'],
      prevention_awareness_score: result['prevention_awareness_score'],
      feedback_comment: result['feedback_comment'],
      model_version: 'gpt-4-turbo-preview'
    )
    
    ai_score.save!
    post.update(ai_evaluated: true)
  end
end
```

### 6.3 AI総評サービス

`app/services/ai_summary_service.rb`：

```ruby
class AiSummaryService
  def initialize(posts, user)
    @posts = posts
    @user = user
  end

  def generate
    client = OpenAI::Client.new(access_token: ENV['OPENAI_API_KEY'])
    
    prompt = build_summary_prompt
    
    response = client.chat(
      parameters: {
        model: "gpt-4-turbo-preview",
        messages: [
          {
            role: "system",
            content: "あなたは成長を分析するAIメンターです。期間中の投稿を分析し、成長ポイントと改善点を抽出してください。"
          },
          {
            role: "user",
            content: prompt
          }
        ],
        temperature: 0.7
      }
    )

    response.dig("choices", 0, "message", "content")
  end

  private

  def build_summary_prompt
    posts_data = @posts.map do |post|
      {
        title: post.title,
        score: post.ai_score&.total_score || 0,
        learning: post.learning
      }
    end

    <<~PROMPT
      以下の期間の投稿データを分析してください：
      
      #{posts_data.to_json}
      
      成長ポイント、改善点、今後のアドバイスを提供してください。
    PROMPT
  end
end
```

---

## 7. リマインド機能の実装

### 7.1 リマインドジョブ

`app/jobs/reminder_notification_job.rb`：

```ruby
class ReminderNotificationJob < ApplicationJob
  queue_as :default

  def perform
    Reminder.pending.find_each do |reminder|
      # メール通知やアプリ内通知を送信
      ReminderMailer.notify(reminder).deliver_later
      # または、アプリ内通知システムを使用
    end
  end
end
```

### 7.2 スケジューラー設定（whenever使用時）

`config/schedule.rb`：

```ruby
every 1.hour do
  runner "ReminderNotificationJob.perform_later"
end
```

### 7.3 Sidekiq設定

`config/initializers/sidekiq.rb`：

```ruby
Sidekiq.configure_server do |config|
  config.redis = { url: ENV['REDIS_URL'] || 'redis://localhost:6379/0' }
end

Sidekiq.configure_client do |config|
  config.redis = { url: ENV['REDIS_URL'] || 'redis://localhost:6379/0' }
end
```

---

## 8. ビューの作成

### 8.1 レイアウト

`app/views/layouts/application.html.erb`：

```erb
<!DOCTYPE html>
<html>
  <head>
    <title>Re_Mind - 失敗を学びに変える</title>
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <%= csrf_meta_tags %>
    <%= csp_meta_tag %>
    <%= stylesheet_link_tag "application", "data-turbo-track": "reload" %>
    <%= javascript_importmap_tags %>
    <%= javascript_include_tag "chartkick" %>
  </head>

  <body>
    <nav>
      <% if user_signed_in? %>
        <%= link_to "ダッシュボード", dashboard_path %>
        <%= link_to "投稿一覧", posts_path %>
        <%= link_to "新しい投稿", new_post_path %>
        <%= link_to "学びの振り返り", reflections_path %>
        <%= link_to "ログアウト", destroy_user_session_path, method: :delete %>
      <% else %>
        <%= link_to "ログイン", new_user_session_path %>
        <%= link_to "新規登録", new_user_registration_path %>
      <% end %>
    </nav>

    <p class="notice"><%= notice %></p>
    <p class="alert"><%= alert %></p>

    <%= yield %>
  </body>
</html>
```

### 8.2 ダッシュボード

`app/views/dashboard/index.html.erb`：

```erb
<h1>ダッシュボード</h1>

<div class="stats">
  <div class="stat-card">
    <h3>平均スコア</h3>
    <p><%= @total_score.round(1) %>点</p>
  </div>
  <div class="stat-card">
    <h3>未完了のリマインド</h3>
    <p><%= @pending_reminders %>件</p>
  </div>
</div>

<h2>最近の投稿</h2>
<% @posts.each do |post| %>
  <div class="post-card">
    <h3><%= link_to post.title, post_path(post) %></h3>
    <p><%= post.content.truncate(100) %></p>
    <% if post.ai_score %>
      <p>スコア: <%= post.ai_score.total_score %>点（<%= post.ai_score.rank %>）</p>
    <% end %>
  </div>
<% end %>
```

### 8.3 投稿フォーム

`app/views/posts/new.html.erb`：

```erb
<h1>新しい失敗ログを投稿</h1>

<%= form_with model: @post, local: true do |f| %>
  <%= f.label :category_id, "カテゴリ" %>
  <%= f.collection_select :category_id, @categories, :id, :name %>

  <%= f.label :title, "タイトル" %>
  <%= f.text_field :title %>

  <%= f.label :content, "失敗の内容" %>
  <%= f.text_area :content %>

  <%= f.label :cause, "原因" %>
  <%= f.text_area :cause %>

  <%= f.label :solution, "対策・改善策" %>
  <%= f.text_area :solution %>

  <%= f.label :learning, "得られた学び" %>
  <%= f.text_area :learning %>

  <%= f.check_box :ai_evaluated, { checked: true }, '1', '0' %>
  <%= f.label :ai_evaluated, "投稿時にAI評価を自動実行する" %>

  <%= f.submit "投稿する" %>
<% end %>
```

### 8.4 投稿詳細

`app/views/posts/show.html.erb`：

```erb
<h1><%= @post.title %></h1>

<div class="post-content">
  <p><strong>カテゴリ:</strong> <%= @post.category.name %></p>
  <p><strong>内容:</strong> <%= @post.content %></p>
  <p><strong>原因:</strong> <%= @post.cause %></p>
  <p><strong>対策:</strong> <%= @post.solution %></p>
  <p><strong>学び:</strong> <%= @post.learning %></p>
</div>

<% if @post.ai_score %>
  <div class="ai-score">
    <h2>AI評価</h2>
    <p>総合スコア: <%= @post.ai_score.total_score %>点（<%= @post.ai_score.rank %>）</p>
    <p>原因分析: <%= @post.ai_score.cause_analysis_score %>点</p>
    <p>対策具体性: <%= @post.ai_score.solution_specificity_score %>点</p>
    <p>学び言語化: <%= @post.ai_score.learning_articulation_score %>点</p>
    <p>再発防止: <%= @post.ai_score.prevention_awareness_score %>点</p>
    <p><%= @post.ai_score.feedback_comment %></p>
  </div>
<% end %>

<h2>リマインドスケジュール</h2>
<% @reminders.each do |reminder| %>
  <div class="reminder-item">
    <p>タイプ: <%= reminder.reminder_type %></p>
    <p>予定日時: <%= reminder.scheduled_at.strftime("%Y年%m月%d日 %H:%M") %></p>
    <% if reminder.completed? %>
      <p>完了済み</p>
    <% else %>
      <%= link_to "振り返りを実施", reminder_path(reminder) %>
    <% end %>
  </div>
<% end %>
```

### 8.5 振り返りページ

`app/views/reflections/index.html.erb`：

```erb
<h1>学びの振り返り</h1>

<div class="chart-container">
  <%= line_chart @scores_by_date, title: "スコア推移" %>
</div>

<div class="summary-section">
  <h2>AI総評を生成</h2>
  <%= form_with url: reflections_generate_summary_path, method: :post, local: false, id: "summary-form" do |f| %>
    <%= f.date_field :start_date %>
    <%= f.date_field :end_date %>
    <%= f.submit "総評を生成" %>
  <% end %>
  
  <div id="summary-result"></div>
</div>
```

---

## 9. フロントエンドの実装

### 9.1 スタイルシート

`app/assets/stylesheets/application.css`：

```css
/* Tailwind CSS風のスタイル */
* {
  margin: 0;
  padding: 0;
  box-sizing: border-box;
}

body {
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
  line-height: 1.6;
  color: #333;
  background-color: #f5f5f5;
}

.container {
  max-width: 1200px;
  margin: 0 auto;
  padding: 20px;
}

.stat-card {
  background: white;
  padding: 20px;
  border-radius: 8px;
  box-shadow: 0 2px 4px rgba(0,0,0,0.1);
  margin: 10px;
}

.post-card {
  background: white;
  padding: 20px;
  margin: 10px 0;
  border-radius: 8px;
  box-shadow: 0 2px 4px rgba(0,0,0,0.1);
}

.ai-score {
  background: #f0f9ff;
  padding: 20px;
  border-radius: 8px;
  margin: 20px 0;
}

/* レスポンシブデザイン */
@media (max-width: 768px) {
  .container {
    padding: 10px;
  }
}
```

### 9.2 JavaScript（総評生成）

`app/javascript/reflections.js`：

```javascript
document.addEventListener('DOMContentLoaded', function() {
  const form = document.getElementById('summary-form');
  if (form) {
    form.addEventListener('submit', function(e) {
      e.preventDefault();
      
      const formData = new FormData(form);
      
      fetch(form.action, {
        method: 'POST',
        body: formData,
        headers: {
          'X-CSRF-Token': document.querySelector('meta[name="csrf-token"]').content
        }
      })
      .then(response => response.json())
      .then(data => {
        document.getElementById('summary-result').innerHTML = 
          '<div class="summary-content">' + data.summary + '</div>';
      })
      .catch(error => {
        console.error('Error:', error);
      });
    });
  }
});
```

---

## 10. テストの実装

### 10.1 モデルテスト

`test/models/post_test.rb`：

```ruby
require "test_helper"

class PostTest < ActiveSupport::TestCase
  test "should create reminders after creation if ai_evaluated" do
    user = users(:one)
    category = categories(:one)
    post = Post.create!(
      user: user,
      category: category,
      title: "Test Post",
      content: "Test content",
      ai_evaluated: true
    )
    
    assert_equal 5, post.reminders.count
  end
end
```

### 10.2 コントローラーテスト

`test/controllers/posts_controller_test.rb`：

```ruby
require "test_helper"

class PostsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in @user
    @category = categories(:one)
  end

  test "should create post" do
    assert_difference('Post.count') do
      post posts_url, params: {
        post: {
          title: "Test",
          content: "Content",
          category_id: @category.id
        }
      }
    end
  end
end
```

---

## 11. デプロイ準備

### 11.1 環境変数の設定

本番環境で必要な環境変数：
- `OPENAI_API_KEY`
- `DATABASE_URL`
- `REDIS_URL`
- `RAILS_MASTER_KEY`

### 11.2 Render用設定

`render.yaml`（オプション）：

```yaml
services:
  - type: web
    name: reflectly
    env: ruby
    buildCommand: bundle install && rails db:migrate
    startCommand: bundle exec puma -C config/puma.rb
    envVars:
      - key: RAILS_ENV
        value: production
      - key: OPENAI_API_KEY
        sync: false
```

### 11.3 本番環境設定

`config/environments/production.rb`の確認・調整

---

## 補足事項

### セキュリティ
- APIキーは環境変数で管理
- CSRF対策はRails標準機能を使用
- SQLインジェクション対策はActiveRecordが自動対応

### パフォーマンス
- N+1クエリ対策（`includes`使用）
- バックグラウンドジョブでAI評価を非同期処理
- キャッシュの活用を検討

### 今後の拡張
- メール通知機能
- プッシュ通知機能
- ソーシャル機能（投稿の共有など）
- エクスポート機能（PDF、CSV）

---

## 開発の進め方

1. **フェーズ1**: 基本機能（認証、投稿、AI評価）
2. **フェーズ2**: リマインド機能
3. **フェーズ3**: 振り返り・可視化機能
4. **フェーズ4**: UI/UX改善
5. **フェーズ5**: テスト・デプロイ

各フェーズで動作確認を行いながら進めることを推奨します。


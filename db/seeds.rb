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
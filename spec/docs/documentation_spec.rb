# frozen_string_literal: true

require 'spec_helper'
require_relative '../../script/llms_full'

RSpec.describe 'Documentation' do
  let(:root) { LlmsFull::ROOT }
  let(:markdown_files) do
    Dir.glob('{README,AGENTS,CLAUDE,UPGRADING,CHANGELOG,CONTRIBUTING,SECURITY}.md',
             base: root) + Dir.glob('docs/**/*.md', base: root)
  end

  it 'keeps llms-full.txt in sync with README and docs (regenerate: ruby script/llms_full.rb > llms-full.txt)' do
    expect(File.read(File.join(root, 'llms-full.txt'))).to eq(LlmsFull.render)
  end

  it 'has no broken relative links' do
    broken = markdown_files.flat_map do |file|
      File.read(File.join(root, file)).scan(/\]\(([^)\s]+)\)/).flatten.filter_map do |target|
        next if target.start_with?('http', '#', 'mailto:')

        path = target.split('#').first
        resolved = File.expand_path(path, File.dirname(File.join(root, file)))
        "#{file} -> #{target}" unless File.exist?(resolved)
      end
    end

    expect(broken).to be_empty
  end

  it 'lists only existing files in llms.txt' do
    prefix = 'https://raw.githubusercontent.com/nejdetkadir/devise-api/main/'
    paths = File.read(File.join(root, 'llms.txt')).scan(/\((#{Regexp.escape(prefix)}[^)]+)\)/).flatten

    expect(paths).not_to be_empty
    expect(paths.map { |url| url.delete_prefix(prefix) }.reject { |p| File.exist?(File.join(root, p)) }).to be_empty
  end
end

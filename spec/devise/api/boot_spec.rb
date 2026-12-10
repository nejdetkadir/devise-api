# frozen_string_literal: true

require 'spec_helper'
require 'open3'
require 'rbconfig'

# Runs in a fresh Ruby process: in this suite the dummy app has long since loaded ActiveRecord::Base.
RSpec.describe 'requiring devise/api' do
  def run_ruby(script)
    lib = File.expand_path('../../../lib', __dir__)
    Open3.capture2e(RbConfig.ruby, '-rbundler/setup', '-I', lib, '-e', script)
  end

  it 'does not load ActiveRecord::Base (host initializers must still be able to configure Active Record)' do
    output, status = run_ruby(<<~'RUBY')
      require 'active_support'
      loaded_from = nil
      ActiveSupport.on_load(:active_record) { loaded_from = caller_locations.map(&:to_s).grep(/devise/).first || 'unknown' }
      require 'devise/api'
      puts(loaded_from ? "LOADED #{loaded_from}" : 'NOT LOADED')
    RUBY

    expect(status).to be_success, output
    expect(output.lines.last.strip).to eq('NOT LOADED')
  end
end

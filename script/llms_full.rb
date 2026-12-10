# frozen_string_literal: true

# Builds llms-full.txt: the user-facing documentation concatenated into one file for LLM tools.
#   ruby script/llms_full.rb > llms-full.txt
# spec/docs/llms_full_spec.rb fails when the committed file is stale.
module LlmsFull
  ROOT = File.expand_path('..', __dir__)

  SOURCES = [
    'README.md',
    'docs/tutorials/getting-started.md',
    *Dir.glob('docs/how-to/*.md', base: ROOT).sort,
    'docs/api-reference.md',
    'docs/configuration.md',
    'docs/data-model.md',
    'docs/services.md',
    'docs/extending.md',
    'docs/architecture.md',
    'docs/analysis/security-review.md',
    'UPGRADING.md'
  ].freeze

  HEADER = <<~TEXT
    # devise-api — full documentation

    > Token-based API authentication for Devise (Rails engine gem): opaque access + refresh tokens stored as SHA-256 digests, refresh rotation with reuse detection, opt-in Warden integration, personal access tokens.

    Generated from the repository by script/llms_full.rb — do not edit by hand. Source: https://github.com/nejdetkadir/devise-api
  TEXT

  def self.render
    SOURCES.each_with_object(+HEADER) do |path, out|
      out << "\n---\n\n<!-- source: #{path} -->\n\n" << File.read(File.join(ROOT, path)).strip << "\n"
    end
  end
end

print LlmsFull.render if $PROGRAM_NAME == __FILE__

require "json"
require "yaml"

rules = File.readlines(".github/CODEOWNERS").map(&:strip).reject { |line| line.empty? || line.start_with?("#") }
abort "Expected one /.github/ ownership rule" unless rules.size == 1 && rules.first.split.first == "/.github/"
owners = rules.first.split.drop(1).map { |user| user.delete_prefix("@") }
abort "Expected individual GitHub owners" if owners.empty? || owners.any? { |user| !user.match?(/\A[a-zA-Z0-9-]+\z/) }

guard = %w[actor triggering_actor].map do |field|
  "contains(fromJSON('#{owners.to_json}'), github.#{field})"
end.join(" && ")

Dir.glob(".github/workflows/*.{yml,yaml}").each do |path|
  YAML.load_file(path).fetch("jobs").each do |name, job|
    condition = job["if"].to_s.strip
    next if condition == guard
    next if condition.start_with?("#{guard} && ") && !condition.include?("||")
    next if condition.start_with?("#{guard} && (") && condition.end_with?(")") && !condition.include?(") ||")

    abort "#{path}: #{name} must check both actors against CODEOWNERS before any other conditions"
  end
end

class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # A line break in a name or title could fake lines in the mail log.
  SINGLE_LINE = { without: /[[:cntrl:]]/, message: "must not contain control characters" }.freeze
end

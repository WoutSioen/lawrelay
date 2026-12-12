require "test_helper"

# Chrome 158 rejects Capybara 3.40's wildcard origin during session cleanup.
# Discard the whole browser session in that case, including storage on other hosts.
module ChromeSessionReset
  def reset!
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError => error
    raise unless error.message.include?("* is not a valid URL")

    quit
  end
end

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ]
  Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeSessionReset) if Capybara::VERSION == "3.40.0"

  # The browser server uses its own connection, so records set up for a system
  # test must be committed before the browser can read them.
  self.use_transactional_tests = false

  def stub_directory_profile_fetch(&response)
    transport = Directory::ProfilePage.singleton_class
    @original_directory_fetch = transport.instance_method(:fetch)
    transport.define_method(:fetch, &response)
    transport.send(:private, :fetch)
  end

  def after_teardown
    super
  ensure
    if @original_directory_fetch
      transport = Directory::ProfilePage.singleton_class
      transport.define_method(:fetch, @original_directory_fetch)
      transport.send(:private, :fetch)
    end
  end

  def fill_assignment_datetime(id, time)
    fill_in id, with: time.strftime("%d/%m/%Y %H:%M")
  end

  def choose_searchable_option(id, value: nil, label: nil)
    source = find("select[id='#{id}']", visible: :all)
    option = source.all("option", visible: :all).find do |candidate|
      value.nil? ? candidate.text(:all) == label : candidate[:value] == value
    end
    assert option, "Expected option #{value || label} in #{id}"
    expected = option[:value]
    text = option.text(:all)
    control = source.find(:xpath, "..")
    input = control.find("input[role='combobox']")
    input.click
    input.set(text)
    control.find("[role='listbox'] [role='option']", exact_text: text).click
    assert_selector("select[id='#{id}']", visible: :all) { |select| select.value == expected }
  end
end

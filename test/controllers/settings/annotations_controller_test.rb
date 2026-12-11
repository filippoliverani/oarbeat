# frozen_string_literal: true

require 'test_helper'

module Settings
  class AnnotationsControllerTest < ActionDispatch::IntegrationTest
    test 'adding an event without a label is rejected with the error shown' do # rubocop:disable Minitest/MultipleAssertions -- nothing saved, the status, the error and the date kept
      sign_in_as_admin

      assert_no_difference -> { Annotation.count } do
        post settings_annotations_path, params: { annotation: { occurred_on: '2026-11-20', label: '' } }
      end

      assert_response :unprocessable_content
      assert_select '#new_annotation_label_error', text: "Label can't be blank"
      assert_select 'input[name="annotation[occurred_on]"][value="2026-11-20"]'
    end

    test 'saving an event without a label is rejected and its row keeps the typed date' do
      sign_in_as_admin
      annotation = Annotation.create!(occurred_on: Date.new(2026, 11, 20), label: 'Feature freeze')

      patch settings_annotation_path(annotation), params: { annotation: { occurred_on: '2026-11-27', label: '' } }

      assert_response :unprocessable_content
      assert_select "#annotation_#{annotation.id}_label_error", text: "Label can't be blank"
      assert_select 'input[name="annotation[occurred_on]"][value="2026-11-27"]'
    end

    test 'saving an event stores the change and returns to the list' do
      sign_in_as_admin
      annotation = Annotation.create!(occurred_on: Date.new(2026, 11, 20), label: 'Feature freeze')

      patch settings_annotation_path(annotation), params: { annotation: { label: 'Code freeze' } }

      assert_redirected_to settings_annotations_path
      assert_equal 'Code freeze', annotation.reload.label
    end

    test 'deleting an event removes it and returns to the list' do
      sign_in_as_admin
      annotation = Annotation.create!(occurred_on: Date.new(2026, 11, 20), label: 'Feature freeze')

      assert_difference -> { Annotation.count }, -1 do
        delete settings_annotation_path(annotation)
      end

      assert_redirected_to settings_annotations_path
    end

    test 'event markers require authentication' do
      get settings_annotations_path

      assert_redirected_to new_session_path
    end

    test 'event markers answer 404 to a member' do
      sign_in_as users(:bob)

      get settings_annotations_path
      index_status = response.status
      post settings_annotations_path, params: { annotation: { occurred_on: '2026-11-20', label: 'Feature freeze' } }
      create_status = response.status

      assert_equal [404, 404], [index_status, create_status]
      assert_equal 0, Annotation.count
    end
  end
end

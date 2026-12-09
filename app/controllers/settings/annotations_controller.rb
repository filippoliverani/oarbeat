# frozen_string_literal: true

module Settings
  class AnnotationsController < ApplicationController
    before_action :set_annotation, only: %i[update destroy]

    def index
      @annotations = newest_first
      @new_annotation = annotation_dated_today
    end

    def create
      @new_annotation = Annotation.new(annotation_params)
      return redirect_to(settings_annotations_path, notice: t('.created')) if @new_annotation.save

      @annotations = newest_first
      render :index, status: :unprocessable_content
    end

    def update
      return redirect_to(settings_annotations_path, notice: t('.updated')) if @annotation.update(annotation_params)

      @annotations = newest_first.map { it == @annotation ? @annotation : it }
      @new_annotation = annotation_dated_today
      render :index, status: :unprocessable_content
    end

    def destroy
      @annotation.destroy!

      redirect_to settings_annotations_path, notice: t('.deleted'), status: :see_other
    end

    private

    def set_annotation
      @annotation = Annotation.find(params.expect(:id))
    end

    def annotation_params
      params.expect(annotation: %i[label note occurred_on])
    end

    def newest_first
      Annotation.order(occurred_on: :desc, id: :desc)
    end

    def annotation_dated_today
      Annotation.new(occurred_on: Date.current)
    end
  end
end

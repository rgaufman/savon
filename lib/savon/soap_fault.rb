# frozen_string_literal: true

module Savon
  class SOAPFault < Error
    def self.present?(http, xml = nil)
      body = xml || http.body
      body = body.scrub('') unless body.valid_encoding?
      fault_node  = body.include?("Fault>")
      soap1_fault = body.match(%r{faultcode/?>}) && body.match(%r{faultstring/?>})
      soap2_fault = body.include?("Code>") && body.include?("Reason>")

      fault_node && (soap1_fault || soap2_fault)
    end

    def initialize(http, nori, xml = nil)
      @xml = xml
      @http = http
      @nori = nori
    end

    attr_reader :http, :nori, :xml

    # Never returns nil, and never raises. `.present?` accepts a body on the strength of
    # the strings it contains, so a response can reach here and still hold no Fault node
    # this parser can resolve: XML the parser rejects, a fault nested below an element
    # other than Envelope/Body, or a non-SOAP envelope that merely mentions those tags.
    # That case used to reach message_by_version(nil), where Nori#find_value calls `each`
    # on it and raises NoMethodError from inside the error formatter, so the caller lost
    # the server's own words and got a crash in their place. The raw body is carried
    # instead, because the one thing a fault nobody could parse still has to do is say
    # what arrived.
    def to_s
      fault = nori.find(to_hash, 'Fault') || nori.find(to_hash, 'ServiceFault')
      message_by_version(fault) || unparsed_fault_message
    end

    def to_hash
      parsed = nori.parse(xml || http.body)
      nori.find(parsed, 'Envelope', 'Body') || {}
    end

    private

    def unparsed_fault_message
      "(unparsed SOAP fault) #{(xml || http.body).to_s.strip}"
    end

    def message_by_version(fault)
      return nil if fault.nil?

      if nori.find(fault, 'faultcode')
        code = nori.find(fault, 'faultcode')
        text = nori.find(fault, 'faultstring')

        "(#{code}) #{text}"
      elsif nori.find(fault, 'Code')
        code = nori.find(fault, 'Code', 'Value')
        text = nori.find(fault, 'Reason', 'Text')

        "(#{code}) #{text}"
      end
    end
  end
end

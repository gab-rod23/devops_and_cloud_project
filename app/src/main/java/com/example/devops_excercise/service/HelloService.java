package com.example.devops_excercise.service;

import org.springframework.stereotype.Service;

import com.example.devops_excercise.dto.HelloResponse;

@Service
public class HelloService {

	private static final String GREETING = "Hello World";

	public HelloResponse getGreeting() {
		return new HelloResponse(GREETING);
	}

}

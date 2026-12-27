package com.example.devops_excercise.service;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

class HelloServiceTest {

	private final HelloService helloService = new HelloService();

	@Test
	void getGreetingReturnsHelloWorld() {
		assertThat(helloService.getGreeting().message()).isEqualTo("Hello World");
	}

}

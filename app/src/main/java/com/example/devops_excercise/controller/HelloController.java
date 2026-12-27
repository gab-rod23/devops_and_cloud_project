package com.example.devops_excercise.controller;

import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import com.example.devops_excercise.dto.HelloResponse;
import com.example.devops_excercise.service.HelloService;

@RestController
@RequestMapping("/api/v1/hello")
public class HelloController {

	private final HelloService helloService;

	public HelloController(HelloService helloService) {
		this.helloService = helloService;
	}

	@GetMapping
	public ResponseEntity<HelloResponse> hello() {
		return ResponseEntity.ok(helloService.getGreeting());
	}

}

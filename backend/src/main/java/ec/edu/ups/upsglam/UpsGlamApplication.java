package ec.edu.ups.upsglam;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

@SpringBootApplication
@ConfigurationPropertiesScan
public class UpsGlamApplication {
    public static void main(String[] args) {
        SpringApplication.run(UpsGlamApplication.class, args);
    }
}
